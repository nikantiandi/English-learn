import 'package:material_ui/material_ui.dart';

/// Qoder 首页中央的小插画：翻开的书、太阳与浮动的字母。
class HeroIllustration extends StatelessWidget {
  const HeroIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 200,
      height: 118,
      child: CustomPaint(painter: _HeroPainter()),
    );
  }
}

class _HeroPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.54),
        width: 158,
        height: 96,
      ),
      Paint()..color = const Color(0xFFF8F4DF),
    );

    canvas.drawCircle(
      Offset(w * 0.215, h * 0.27),
      15,
      Paint()..color = const Color(0xFFF2D06B),
    );

    final cloud = Paint()..color = const Color(0xFFFFFFFF);
    canvas.drawCircle(Offset(w * 0.69, h * 0.21), 10, cloud);
    canvas.drawCircle(Offset(w * 0.755, h * 0.175), 13, cloud);
    canvas.drawCircle(Offset(w * 0.825, h * 0.215), 9, cloud);

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.87),
        width: 132,
        height: 12,
      ),
      Paint()..color = const Color(0xFFEDE8D2),
    );

    final pagePaint = Paint()..color = const Color(0xFFFFFDF4);
    final edge = Paint()
      ..color = const Color(0xFFDCD5B9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    final left = Path()
      ..moveTo(w * 0.50, h * 0.44)
      ..lineTo(w * 0.24, h * 0.38)
      ..quadraticBezierTo(w * 0.20, h * 0.40, w * 0.225, h * 0.47)
      ..lineTo(w * 0.31, h * 0.74)
      ..quadraticBezierTo(w * 0.35, h * 0.80, w * 0.41, h * 0.76)
      ..lineTo(w * 0.50, h * 0.68)
      ..close();
    final right = Path()
      ..moveTo(w * 0.50, h * 0.44)
      ..lineTo(w * 0.76, h * 0.38)
      ..quadraticBezierTo(w * 0.80, h * 0.40, w * 0.775, h * 0.47)
      ..lineTo(w * 0.69, h * 0.74)
      ..quadraticBezierTo(w * 0.65, h * 0.80, w * 0.59, h * 0.76)
      ..lineTo(w * 0.50, h * 0.68)
      ..close();

    canvas.drawPath(left, pagePaint);
    canvas.drawPath(left, edge);
    canvas.drawPath(right, pagePaint);
    canvas.drawPath(right, edge);

    final linePaint = Paint()
      ..color = const Color(0xFFD9DCC1)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final dy = h * 0.525 + i * h * 0.055;
      canvas.drawLine(
        Offset(w * 0.285, dy + 2),
        Offset(w * 0.43, dy - 1),
        linePaint,
      );
      canvas.drawLine(
        Offset(w * 0.57, dy - 1),
        Offset(w * 0.715, dy + 2),
        linePaint,
      );
    }

    canvas.drawLine(
      Offset(w * 0.50, h * 0.44),
      Offset(w * 0.50, h * 0.68),
      Paint()
        ..color = const Color(0xFFDCD5B9)
        ..strokeWidth = 2,
    );

    final bookmark = Path()
      ..moveTo(w * 0.655, h * 0.392)
      ..lineTo(w * 0.72, h * 0.386)
      ..lineTo(w * 0.703, h * 0.535)
      ..lineTo(w * 0.688, h * 0.495)
      ..lineTo(w * 0.672, h * 0.532)
      ..close();
    canvas.drawPath(bookmark, Paint()..color = const Color(0xFF8FA868));

    _letter(
      canvas,
      'A',
      Offset(w * 0.105, h * 0.455),
      17,
      const Color(0xFFC2B68B),
    );
    _letter(
      canvas,
      '文',
      Offset(w * 0.845, h * 0.48),
      14,
      const Color(0xFFBFC69C),
    );
  }

  void _letter(
    Canvas canvas,
    String text,
    Offset offset,
    double fontSize,
    Color color,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: color,
          fontFamily: 'Microsoft YaHei UI',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
