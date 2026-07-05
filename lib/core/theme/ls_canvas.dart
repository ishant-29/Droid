import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'app_palette.dart';
import '../utils/motion.dart';

class BackgroundCanvas extends StatefulWidget {
  final Widget child;

  const BackgroundCanvas({super.key, required this.child});

  @override
  State<BackgroundCanvas> createState() => _BackgroundCanvasState();
}

class _BackgroundCanvasState extends State<BackgroundCanvas>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 15),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      if (_controller.isAnimating) _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Stack(
      children: [
        Positioned.fill(child: Container(color: p.auroraBase)),
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final val = _controller.value * 2 * math.pi;

              final dx1 = math.sin(val) * 0.05;
              final dy1 = math.cos(val) * 0.05;

              final dx2 = math.cos(val + 1) * 0.06;
              final dy2 = math.sin(val + 1) * 0.04;

              final dx3 = math.sin(val + 2) * 0.04;
              final dy3 = math.cos(val + 2) * 0.05;

              return Stack(
                children: [
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(-0.6 + dx1, -0.8 + dy1),
                          radius: 1.2,
                          colors: [p.auroraAzure, Colors.transparent],
                          stops: const [0.0, 0.7],
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(0.7 + dx2, -0.7 + dy2),
                          radius: 1.0,
                          colors: [p.auroraCyan, Colors.transparent],
                          stops: const [0.0, 0.7],
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(0.4 + dx3, 0.9 + dy3),
                          radius: 1.1,
                          colors: [p.auroraViolet, Colors.transparent],
                          stops: const [0.0, 0.7],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        Positioned.fill(child: widget.child),
      ],
    );
  }
}
