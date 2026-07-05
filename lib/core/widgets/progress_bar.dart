import 'package:flutter/material.dart';
import '../theme/app_palette.dart';
import '../utils/motion.dart';

enum ProgressDirection { send, receive, brand }

class ProgressBar extends StatefulWidget {
  final double value;
  final ProgressDirection direction;
  final bool active;
  final double height;
  final bool showMeta;
  final String? percentText;
  final String? leftMeta;
  final String? rightMeta;

  const ProgressBar({
    super.key,
    required this.value,
    this.direction = ProgressDirection.send,
    this.active = true,
    this.height = 8.0,
    this.showMeta = false,
    this.percentText,
    this.leftMeta,
    this.rightMeta,
  });

  @override
  State<ProgressBar> createState() => _ProgressBarState();
}

class _ProgressBarState extends State<ProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
  }

  void _syncShimmer() {
    final run = widget.active && !Motion.reduced(context);
    if (run && !_shimmerController.isAnimating) {
      _shimmerController.repeat();
    } else if (!run && _shimmerController.isAnimating) {
      _shimmerController.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncShimmer();
  }

  @override
  void didUpdateWidget(covariant ProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncShimmer();
  }

  @override
  void dispose() {
    _shimmerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pct = widget.value.clamp(0.0, 1.0);
    final active = widget.active && !Motion.reduced(context);

    LinearGradient fillGradient;
    Color glowColor;

    switch (widget.direction) {
      case ProgressDirection.receive:
        fillGradient = LinearGradient(
          colors: [p.violet, p.azureBright],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
        glowColor = p.violet;
        break;
      case ProgressDirection.brand:
        fillGradient = LinearGradient(
          colors: [p.azure, p.cyan, p.violet],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        );
        glowColor = p.azure;
        break;
      case ProgressDirection.send:
        fillGradient = LinearGradient(
          colors: [p.azureBright, p.cyan],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
        glowColor = p.cyan;
        break;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          height: widget.height,
          decoration: BoxDecoration(
            color: p.glassBgStrong,
            borderRadius: BorderRadius.circular(9999),
            border: Border.all(color: p.glassStroke, width: 1.0),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9999),
            child: Stack(
              children: [
                // Ease toward the latest value so chunky progress updates
                // render as a glide rather than discrete jumps.
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: pct),
                  duration: Motion.reduced(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 260),
                  curve: Motion.easeOut,
                  builder: (context, animatedPct, child) =>
                      FractionallySizedBox(
                        widthFactor: animatedPct.clamp(0.0, 1.0),
                        alignment: Alignment.centerLeft,
                        child: child,
                      ),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: fillGradient,
                      borderRadius: BorderRadius.circular(9999),
                      boxShadow: [
                        BoxShadow(
                          color: glowColor.withValues(alpha: 0.4),
                          blurRadius: 8.0,
                          spreadRadius: -1.0,
                        ),
                      ],
                    ),
                    child: active
                        ? AnimatedBuilder(
                            animation: _shimmerController,
                            builder: (context, _) {
                              final offset = _shimmerController.value;
                              return Container(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment(-2.0 + offset * 4.0, 0),
                                    end: Alignment(-1.0 + offset * 4.0, 0),
                                    colors: [
                                      Colors.transparent,
                                      Colors.white.withValues(alpha: 0.45),
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                              );
                            },
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.showMeta) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (widget.leftMeta != null)
                Text(
                  widget.leftMeta!,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    color: p.textBody,
                  ),
                )
              else
                const SizedBox.shrink(),
              if (widget.percentText != null)
                Text(
                  widget.percentText!,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: p.azureBright,
                  ),
                )
              else
                const SizedBox.shrink(),
              if (widget.rightMeta != null)
                Text(
                  widget.rightMeta!,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    color: p.textMuted,
                  ),
                )
              else
                const SizedBox.shrink(),
            ],
          ),
        ],
      ],
    );
  }
}
