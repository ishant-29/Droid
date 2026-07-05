import 'dart:math' as math;
import 'package:flutter/widgets.dart';

/// Motion helpers honoring the platform "reduce / remove animations"
/// accessibility setting. Ambient, looping animations (the aurora drift, the
/// radar sweep, badge pulses, the progress shimmer) are decorative — when the
/// user has asked the OS to reduce motion we freeze them to a calm static frame
/// rather than running them anyway.
class Motion {
  const Motion._();

  /// Whether the platform has requested reduced/removed animations.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  /// Standard ease-out curve for UI entrances/feedback (strong, no sluggish
  /// ease-in). Matches the project's 150–250ms interaction budget.
  static const Curve easeOut = Curves.easeOutCubic;
}

/// One-shot entrance animation: fade + rise + slight scale, with an optional
/// per-item stagger via [index]. The stagger is encoded as an [Interval] on a
/// single controller (never a Timer), so widget tests can't leak pending
/// timers and disposal is trivial. Honors reduce-motion by snapping to the
/// settled frame.
class Entrance extends StatefulWidget {
  final Widget child;

  /// Position in a staggered list; each step delays the start by [step].
  final int index;
  final Duration step;
  final Duration duration;

  /// Vertical rise, as a fraction of the child's height.
  final double slideY;
  final double scaleFrom;

  const Entrance({
    super.key,
    required this.child,
    this.index = 0,
    this.step = const Duration(milliseconds: 55),
    this.duration = const Duration(milliseconds: 340),
    this.slideY = 0.06,
    this.scaleFrom = 0.98,
  });

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _anim;

  @override
  void initState() {
    super.initState();
    // Cap the stagger so late items in a long list don't take seconds to show.
    final delay = widget.step * math.min(widget.index, 12);
    final total = widget.duration + delay;
    _controller = AnimationController(vsync: this, duration: total);
    final start = total.inMicroseconds == 0
        ? 0.0
        : delay.inMicroseconds / total.inMicroseconds;
    _anim = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, 1.0, curve: Motion.easeOut),
    );
    _controller.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) _controller.value = 1.0;
  }

  @override
  void dispose() {
    _anim.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _anim,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: Offset(0, widget.slideY),
          end: Offset.zero,
        ).animate(_anim),
        child: ScaleTransition(
          scale: Tween<double>(
            begin: widget.scaleFrom,
            end: 1.0,
          ).animate(_anim),
          child: widget.child,
        ),
      ),
    );
  }
}
