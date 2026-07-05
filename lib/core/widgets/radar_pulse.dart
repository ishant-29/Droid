import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_palette.dart';
import '../utils/motion.dart';

class RadarPulse extends StatefulWidget {
  final double size;
  final bool scanning;
  final IconData icon;
  final int rings;
  final Color? color;

  const RadarPulse({
    super.key,
    this.size = 220.0,
    this.scanning = true,
    this.icon = Icons.radar,
    this.rings = 3,
    this.color,
  });

  @override
  State<RadarPulse> createState() => _RadarPulseState();
}

class _RadarPulseState extends State<RadarPulse> with TickerProviderStateMixin {
  late final AnimationController _sweepController;
  late final AnimationController _pulseController;
  late final AnimationController _breatheController;

  @override
  void initState() {
    super.initState();
    _sweepController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    _breatheController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
  }

  void _startAnimations() {
    _sweepController.repeat();
    _pulseController.repeat();
    _breatheController.repeat(reverse: true);
  }

  void _stopAnimations() {
    _sweepController.stop();
    _pulseController.stop();
    _breatheController.stop();
  }

  void _syncAnimations() {
    final run = widget.scanning && !Motion.reduced(context);
    if (run && !_sweepController.isAnimating) {
      _startAnimations();
    } else if (!run && _sweepController.isAnimating) {
      _stopAnimations();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimations();
  }

  @override
  void didUpdateWidget(covariant RadarPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimations();
  }

  @override
  void dispose() {
    _sweepController.dispose();
    _pulseController.dispose();
    _breatheController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final effectiveColor = widget.color ?? p.cyan;
    final centerSize = widget.size * 0.28;
    final active = widget.scanning && !Motion.reduced(context);

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: Listenable.merge([_sweepController, _pulseController]),
              builder: (context, _) {
                return CustomPaint(
                  painter: _RadarPainter(
                    scanning: active,
                    sweepValue: _sweepController.value,
                    pulseValue: _pulseController.value,
                    color: effectiveColor,
                    strokeColor: p.glassStroke,
                    ringsCount: widget.rings,
                  ),
                );
              },
            ),
          ),
          AnimatedBuilder(
            animation: _breatheController,
            builder: (context, child) {
              final double scale = active
                  ? 1.0 + (_breatheController.value * 0.05)
                  : 1.0;
              final double opacity = active
                  ? 0.7 + (_breatheController.value * 0.3)
                  : 1.0;
              return Transform.scale(
                scale: scale,
                child: Opacity(opacity: opacity, child: child),
              );
            },
            child: Container(
              width: centerSize,
              height: centerSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [p.azureBright, p.cyan],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: effectiveColor.withValues(alpha: 0.55),
                    blurRadius: 15.0,
                    spreadRadius: 1.0,
                  ),
                ],
              ),
              child: Icon(
                widget.icon,
                size: widget.size * 0.12,
                color: p.textOnAccent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  final bool scanning;
  final double sweepValue;
  final double pulseValue;
  final Color color;
  final Color strokeColor;
  final int ringsCount;

  _RadarPainter({
    required this.scanning,
    required this.sweepValue,
    required this.pulseValue,
    required this.color,
    required this.strokeColor,
    required this.ringsCount,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = size.width / 2;

    final guidePaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (final frac in [0.95, 0.66, 0.38]) {
      canvas.drawCircle(center, maxRadius * frac, guidePaint);
    }

    if (scanning) {
      for (int i = 0; i < ringsCount; i++) {
        final double progress = (pulseValue - (i / ringsCount)) % 1.0;
        final double radiusFrac = 0.34 + (progress * 0.61);
        final double radius = maxRadius * radiusFrac;
        final double opacity = math.max(0.0, 0.7 * (1.0 - progress));

        final pulsePaint = Paint()
          ..color = color.withValues(alpha: opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5;
        canvas.drawCircle(center, radius, pulsePaint);
      }

      final rect = Rect.fromCircle(center: center, radius: maxRadius * 0.95);
      final double rotationAngle = sweepValue * 2 * math.pi;

      final sweepPaint = Paint()
        ..shader = SweepGradient(
          colors: [
            Colors.transparent,
            color.withValues(alpha: 0.18),
            color.withValues(alpha: 0.02),
            Colors.transparent,
          ],
          stops: const [0.0, 0.12, 0.25, 0.4],
          transform: GradientRotation(rotationAngle),
        ).createShader(rect)
        ..style = PaintingStyle.fill;

      canvas.save();
      final clippedPath = Path.combine(
        PathOperation.difference,
        Path()
          ..addOval(Rect.fromCircle(center: center, radius: maxRadius * 0.95)),
        Path()
          ..addOval(Rect.fromCircle(center: center, radius: maxRadius * 0.28)),
      );
      canvas.clipPath(clippedPath);
      canvas.drawOval(rect, sweepPaint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) {
    return oldDelegate.scanning != scanning ||
        oldDelegate.sweepValue != sweepValue ||
        oldDelegate.pulseValue != pulseValue ||
        oldDelegate.color != color ||
        oldDelegate.strokeColor != strokeColor ||
        oldDelegate.ringsCount != ringsCount;
  }
}
