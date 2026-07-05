import 'package:flutter/material.dart';
import '../theme/app_palette.dart';
import '../utils/motion.dart';

enum BadgeTone { ok, warn, danger, info, send, receive, muted }

class StatusBadge extends StatefulWidget {
  final String? status;
  final String? label;
  final BadgeTone? tone;
  final bool pulse;

  const StatusBadge({
    super.key,
    this.status,
    this.label,
    this.tone,
    this.pulse = false,
  });

  @override
  State<StatusBadge> createState() => _StatusBadgeState();
}

class _StatusBadgeState extends State<StatusBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  void _syncPulse() {
    final run = widget.pulse && !Motion.reduced(context);
    if (run && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (!run && _pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.value = 0.0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant StatusBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final statusKey = widget.status?.toLowerCase() ?? '';

    BadgeTone resolvedTone = BadgeTone.muted;
    String resolvedLabel = widget.label ?? widget.status ?? '—';

    final Map<String, _StatusEntry> statusMap = {
      'completed': _StatusEntry(BadgeTone.ok, 'Completed'),
      'connected': _StatusEntry(BadgeTone.ok, 'Connected'),
      'online': _StatusEntry(BadgeTone.ok, 'Online'),
      'transferring': _StatusEntry(BadgeTone.info, 'Transferring'),
      'accepted': _StatusEntry(BadgeTone.info, 'Connected'),
      'pending': _StatusEntry(BadgeTone.warn, 'Pending'),
      'paused': _StatusEntry(BadgeTone.warn, 'Paused'),
      'failed': _StatusEntry(BadgeTone.danger, 'Failed'),
      'cancelled': _StatusEntry(BadgeTone.danger, 'Cancelled'),
      'rejected': _StatusEntry(BadgeTone.danger, 'Rejected'),
      'sent': _StatusEntry(BadgeTone.send, 'Sent'),
      'received': _StatusEntry(BadgeTone.receive, 'Received'),
    };

    if (statusMap.containsKey(statusKey)) {
      resolvedTone = statusMap[statusKey]!.tone;
      if (widget.label == null) {
        resolvedLabel = statusMap[statusKey]!.label;
      }
    }

    if (widget.tone != null) {
      resolvedTone = widget.tone!;
    }

    Color color;
    Color bgColor;

    switch (resolvedTone) {
      case BadgeTone.ok:
        color = p.success;
        bgColor = p.successSoft;
        break;
      case BadgeTone.warn:
        color = p.warning;
        bgColor = p.warningSoft;
        break;
      case BadgeTone.danger:
        color = p.error;
        bgColor = p.errorSoft;
        break;
      case BadgeTone.info:
        color = p.azureBright;
        bgColor = p.infoSoft;
        break;
      case BadgeTone.send:
        color = p.cyan;
        bgColor = p.glassTintCyan;
        break;
      case BadgeTone.receive:
        color = p.violetLight;
        bgColor = p.violetSoft;
        break;
      case BadgeTone.muted:
        color = p.textMuted;
        bgColor = p.glassBgStrong;
        break;
    }

    final textWidget = Text(
      resolvedLabel.toUpperCase(),
      style: TextStyle(
        color: color,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        fontFamily: 'monospace',
      ),
    );

    final pulse = widget.pulse && !Motion.reduced(context);
    final dotWidget = pulse
        ? AnimatedBuilder(
            animation: _pulseController,
            builder: (context, _) {
              final val = _pulseController.value;
              return Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.5 + 0.4 * val),
                      blurRadius: 4.0 + 6.0 * val,
                      spreadRadius: 1.0 * val,
                    ),
                  ],
                ),
              );
            },
          )
        : Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 6.0),
              ],
            ),
          );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: color.withValues(alpha: 0.13), width: 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [dotWidget, const SizedBox(width: 6), textWidget],
      ),
    );
  }
}

class _StatusEntry {
  final BadgeTone tone;
  final String label;
  _StatusEntry(this.tone, this.label);
}
