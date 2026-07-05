import 'dart:ui';
import 'package:flutter/material.dart';
import '../theme/app_palette.dart';

enum GlassTier { base, strong, solid }

enum GlassGlow { none, azure, cyan, violet, ok }

class GlassCard extends StatefulWidget {
  final Widget child;
  final GlassTier tier;
  final GlassGlow glow;
  final bool interactive;
  final bool selected;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final VoidCallback? onTap;
  final double? width;
  final double? height;
  final AlignmentGeometry? alignment;
  final BoxConstraints? constraints;

  const GlassCard({
    super.key,
    required this.child,
    this.tier = GlassTier.base,
    this.glow = GlassGlow.none,
    this.interactive = false,
    this.selected = false,
    this.padding = const EdgeInsets.all(16.0),
    this.radius = 20.0,
    this.onTap,
    this.width,
    this.height,
    this.alignment,
    this.constraints,
  });

  @override
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final borderRadius = BorderRadius.circular(widget.radius);

    Color bgColor;
    switch (widget.tier) {
      case GlassTier.strong:
        bgColor = p.glassBgStrong;
        break;
      case GlassTier.solid:
        bgColor = p.surfaceSolid;
        break;
      case GlassTier.base:
        bgColor = p.glassBg;
        break;
    }

    if (widget.interactive && _isHovered) {
      bgColor = p.glassBgHover;
    }

    final shadows = <BoxShadow>[];

    shadows.add(
      BoxShadow(
        color: p.cardShadow,
        offset: const Offset(0, 16),
        blurRadius: 40,
        spreadRadius: -16,
      ),
    );

    final glowType = widget.selected && widget.glow == GlassGlow.none
        ? GlassGlow.azure
        : widget.glow;

    switch (glowType) {
      case GlassGlow.azure:
        shadows.addAll([
          BoxShadow(
            color: p.azure.withValues(alpha: 0.35),
            offset: const Offset(0, 8),
            blurRadius: 30,
            spreadRadius: -6,
          ),
          BoxShadow(
            color: p.azure.withValues(alpha: 0.20),
            offset: Offset.zero,
            blurRadius: 1,
            spreadRadius: 0.5,
          ),
        ]);
        break;
      case GlassGlow.cyan:
        shadows.addAll([
          BoxShadow(
            color: p.cyan.withValues(alpha: 0.45),
            offset: const Offset(0, 8),
            blurRadius: 30,
            spreadRadius: -6,
          ),
          BoxShadow(
            color: p.cyan.withValues(alpha: 0.20),
            offset: Offset.zero,
            blurRadius: 1,
            spreadRadius: 0.5,
          ),
        ]);
        break;
      case GlassGlow.violet:
        shadows.addAll([
          BoxShadow(
            color: p.violet.withValues(alpha: 0.45),
            offset: const Offset(0, 8),
            blurRadius: 30,
            spreadRadius: -6,
          ),
          BoxShadow(
            color: p.violet.withValues(alpha: 0.20),
            offset: Offset.zero,
            blurRadius: 1,
            spreadRadius: 0.5,
          ),
        ]);
        break;
      case GlassGlow.ok:
        shadows.add(
          BoxShadow(
            color: p.success.withValues(alpha: 0.5),
            offset: const Offset(0, 8),
            blurRadius: 30,
            spreadRadius: -8,
          ),
        );
        break;
      case GlassGlow.none:
        if (widget.interactive && _isHovered) {
          shadows.add(
            BoxShadow(
              color: p.azure.withValues(alpha: 0.25),
              offset: Offset.zero,
              blurRadius: 40,
              spreadRadius: -4,
            ),
          );
        }
        break;
    }

    double scale = 1.0;
    double translateY = 0.0;

    if (widget.interactive) {
      if (_isPressed) {
        scale = 0.97;
      } else if (_isHovered) {
        translateY = -2.0;
      }
    }

    final cardContent = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      transform: Matrix4.identity()
        ..translateByDouble(0.0, translateY, 0.0, 1.0)
        ..scaleByDouble(scale, scale, 1.0, 1.0),
      alignment: widget.alignment,
      width: widget.width,
      height: widget.height,
      constraints: widget.constraints,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: borderRadius,
        boxShadow: shadows,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: widget.tier == GlassTier.solid ? 0.0 : 18.0,
            sigmaY: widget.tier == GlassTier.solid ? 0.0 : 18.0,
          ),
          child: CustomPaint(
            foregroundPainter: GlassBorderPainter(
              borderRadius: borderRadius,
              strokeColor: widget.selected
                  ? p.glassStrokeStrong
                  : p.glassStroke,
              highlightColor: Colors.white.withValues(
                alpha: widget.selected ? 0.35 : 0.18,
              ),
            ),
            child: Padding(
              padding: widget.padding ?? EdgeInsets.zero,
              child: widget.child,
            ),
          ),
        ),
      ),
    );

    if (widget.onTap != null || widget.interactive) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _isPressed = true),
          onTapUp: (_) => setState(() => _isPressed = false),
          onTapCancel: () => setState(() => _isPressed = false),
          onTap: widget.onTap,
          child: cardContent,
        ),
      );
    }

    return cardContent;
  }
}

class GlassBorderPainter extends CustomPainter {
  final BorderRadius borderRadius;
  final Color strokeColor;
  final Color highlightColor;

  GlassBorderPainter({
    required this.borderRadius,
    required this.strokeColor,
    required this.highlightColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final RRect rrect = borderRadius.toRRect(rect);

    final paintBorder = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawRRect(rrect, paintBorder);

    final path = Path()
      ..moveTo(rrect.left + rrect.tlRadius.x, rrect.top)
      ..lineTo(rrect.right - rrect.trRadius.x, rrect.top);

    final paintHighlight = Paint()
      ..color = highlightColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(path, paintHighlight);
  }

  @override
  bool shouldRepaint(covariant GlassBorderPainter oldDelegate) {
    return oldDelegate.strokeColor != strokeColor ||
        oldDelegate.highlightColor != highlightColor ||
        oldDelegate.borderRadius != borderRadius;
  }
}
