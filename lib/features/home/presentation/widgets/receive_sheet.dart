import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/utils/motion.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../discovery/presentation/providers/discovery_provider.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../transfer/presentation/providers/transfer_provider.dart';

Future<void> showReceiveSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => const _ReceiveSheet(),
  );
}

class _ReceiveSheet extends ConsumerWidget {
  const _ReceiveSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final settings = ref.watch(settingsProvider);
    final transferService = ref.watch(transferServiceProvider);
    final localIpAsync = ref.watch(localIpProvider);

    final ip = localIpAsync.maybeWhen(data: (v) => v, orElse: () => '');
    final port = transferService.isRunning
        ? transferService.port
        : AppConstants.defaultPort;
    final address = ip.isEmpty ? '' : '$ip:$port';
    final discoverable = settings.isDiscoverable;

    IconData deviceIcon = Icons.smartphone;
    if (Platform.isWindows) {
      deviceIcon = Icons.laptop;
    } else if (Platform.isMacOS) {
      deviceIcon = Icons.desktop_mac;
    } else if (Platform.isLinux) {
      deviceIcon = Icons.desktop_windows;
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: GlassCard(
          tier: GlassTier.strong,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: p.glassStrokeStrong,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Ready to receive',
                style: TextStyle(
                  color: p.textStrong,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'This device is listening. On the other device, tap Send and pick this one.',
                style: TextStyle(
                  color: p.textMuted,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),

              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: p.glassBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.glassStroke),
                ),
                child: Row(
                  children: [
                    _WaitingAvatar(icon: deviceIcon, active: discoverable),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            settings.deviceName,
                            style: TextStyle(
                              color: p.textStrong,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          StatusBadge(
                            tone: discoverable ? BadgeTone.ok : BadgeTone.muted,
                            label: discoverable ? 'Discoverable' : 'Hidden',
                            pulse: discoverable,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              _AddressRow(address: address),
              const SizedBox(height: 12),

              Container(
                padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                decoration: BoxDecoration(
                  color: p.glassBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.glassStroke),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Visible to nearby devices',
                        style: TextStyle(
                          color: p.textStrong,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Switch(
                      value: discoverable,
                      activeThumbColor: p.cyan,
                      activeTrackColor: p.glassTintAzure,
                      inactiveThumbColor: p.textMuted,
                      inactiveTrackColor: p.glassBgStrong,
                      onChanged: (v) => ref
                          .read(settingsProvider.notifier)
                          .toggleDiscoverability(v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(Icons.wifi, size: 15, color: p.textFaint),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      ip.isEmpty
                          ? 'Not connected to a network yet.'
                          : 'Both devices must be on the same Wi‑Fi.',
                      style: TextStyle(color: p.textFaint, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddressRow extends StatelessWidget {
  const _AddressRow({required this.address});
  final String address;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasAddress = address.isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: p.glassBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.glassStroke),
      ),
      child: Row(
        children: [
          Icon(Icons.lan_outlined, size: 18, color: p.azureBright),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Address',
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hasAddress ? address : 'No network',
                  style: TextStyle(
                    color: hasAddress ? p.textStrong : p.textFaint,
                    fontSize: 14,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          if (hasAddress)
            IconButton(
              icon: Icon(Icons.copy_all_outlined, size: 18, color: p.textMuted),
              tooltip: 'Copy address',
              onPressed: () {
                Clipboard.setData(ClipboardData(text: address));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    backgroundColor: p.canvasRaised,
                    content: Text(
                      'Address copied',
                      style: TextStyle(color: p.textStrong),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _WaitingAvatar extends StatefulWidget {
  const _WaitingAvatar({required this.icon, required this.active});
  final IconData icon;
  final bool active;

  @override
  State<_WaitingAvatar> createState() => _WaitingAvatarState();
}

class _WaitingAvatarState extends State<_WaitingAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
  }

  void _sync() {
    final reduce = Motion.reduced(context);
    final shouldRun = widget.active && !reduce;
    if (shouldRun && !_c.isAnimating) {
      _c.repeat();
    } else if (!shouldRun && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _WaitingAvatar old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: 52,
      height: 52,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (widget.active)
            AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final v = _c.value;
                return Container(
                  width: 36 + v * 16,
                  height: 36 + v * 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: p.success.withValues(alpha: 0.5 * (1 - v)),
                    ),
                  ),
                );
              },
            ),
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.glassBgStrong,
              border: Border.all(color: p.glassStroke),
            ),
            child: Icon(widget.icon, color: p.azureBright, size: 22),
          ),
        ],
      ),
    );
  }
}
