import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_palette.dart';

class DroidLogo extends StatelessWidget {
  final double size;

  const DroidLogo({super.key, this.size = 24.0});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _DroidLogoPainter(colorFrom: p.azureBright, colorTo: p.cyan),
      ),
    );
  }
}

class _DroidLogoPainter extends CustomPainter {
  final Color colorFrom;
  final Color colorTo;

  _DroidLogoPainter({required this.colorFrom, required this.colorTo});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.08
      ..strokeCap = StrokeCap.round;

    final rect = Rect.fromCircle(center: center, radius: radius * 0.85);

    final gradient = LinearGradient(
      colors: [colorFrom, colorTo],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );
    paint.shader = gradient.createShader(
      Rect.fromLTWH(0, 0, size.width, size.height),
    );

    canvas.drawArc(rect, -math.pi / 4, math.pi * 0.6, false, paint);
    canvas.drawArc(rect, math.pi * 0.45, math.pi * 0.6, false, paint);
    canvas.drawArc(rect, math.pi * 1.15, math.pi * 0.6, false, paint);

    final fillPaint = Paint()
      ..style = PaintingStyle.fill
      ..shader = paint.shader;

    canvas.drawCircle(center, radius * 0.22, fillPaint);

    final linkPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.05
      ..strokeCap = StrokeCap.round;
    linkPaint.shader = paint.shader;

    canvas.drawLine(
      Offset(center.dx - radius * 0.2, center.dy - radius * 0.2),
      Offset(center.dx - radius * 0.5, center.dy - radius * 0.5),
      linkPaint,
    );
    canvas.drawLine(
      Offset(center.dx + radius * 0.2, center.dy - radius * 0.2),
      Offset(center.dx + radius * 0.5, center.dy - radius * 0.5),
      linkPaint,
    );

    canvas.drawCircle(
      Offset(center.dx - radius * 0.5, center.dy - radius * 0.5),
      radius * 0.1,
      fillPaint,
    );
    canvas.drawCircle(
      Offset(center.dx + radius * 0.5, center.dy - radius * 0.5),
      radius * 0.1,
      fillPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _DroidLogoPainter oldDelegate) =>
      oldDelegate.colorFrom != colorFrom || oldDelegate.colorTo != colorTo;
}
