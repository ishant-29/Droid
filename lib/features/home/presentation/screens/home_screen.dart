import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/utils/motion.dart';
import '../../../../core/utils/share_actions.dart';
import '../../../../core/widgets/ls_scaffold.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../core/widgets/droid_logo.dart';
import '../widgets/receive_sheet.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../transfer/presentation/providers/transfer_provider.dart';
import '../../../history/presentation/providers/history_provider.dart';
import '../../../discovery/presentation/providers/discovery_provider.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final settings = ref.watch(settingsProvider);
    final activeTransfers = ref.watch(transferProvider);
    final historyRecords = ref.watch(historyProvider);
    final discoveryState = ref.watch(discoveryProvider);
    final localIpAsync = ref.watch(localIpProvider);
    final transferService = ref.watch(transferServiceProvider);

    final activeSessions = activeTransfers
        .where(
          (s) => ['pending', 'accepted', 'transferring'].contains(s.status),
        )
        .toList();
    final activeCount = activeSessions.length;
    final transferringCount = activeSessions
        .where((s) => s.status == 'transferring')
        .length;
    final historyCount = historyRecords.length;
    final devicesCount = discoveryState.devices.length;

    final ipString = localIpAsync.maybeWhen(data: (ip) => ip, orElse: () => '');
    final port = transferService.isRunning
        ? transferService.port
        : AppConstants.defaultPort;
    final addressLine = ipString.isEmpty
        ? 'No network'
        : '$ipString · port $port';

    IconData deviceIcon = Icons.smartphone;
    if (Platform.isWindows) {
      deviceIcon = Icons.laptop;
    } else if (Platform.isMacOS) {
      deviceIcon = Icons.desktop_mac;
    } else if (Platform.isLinux) {
      deviceIcon = Icons.desktop_windows;
    }

    return LsScaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const DroidLogo(size: 24),
            const SizedBox(width: 8),
            Text(
              AppConstants.appName,
              style: TextStyle(
                color: p.textStrong,
                fontWeight: FontWeight.w900,
                fontSize: 20,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.settings_outlined, color: p.textStrong),
            onPressed: () => context.go('/settings'),
            tooltip: 'Settings',
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),

            Entrance(
              index: 0,
              child: GlassCard(
                glow: GlassGlow.azure,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Stack(
                      children: [
                        Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: p.glassBgStrong,
                            border: Border.all(color: p.glassStroke),
                          ),
                          child: Icon(
                            deviceIcon,
                            color: p.azureBright,
                            size: 26,
                          ),
                        ),
                        if (settings.isDiscoverable)
                          Positioned(
                            right: 1,
                            bottom: 1,
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: p.success,
                                border: Border.all(color: p.canvas, width: 2),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            settings.deviceName,
                            style: TextStyle(
                              color: p.textStrong,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            addressLine,
                            style: TextStyle(
                              color: p.textMuted,
                              fontSize: 12,
                              fontFamily: 'monospace',
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusBadge(
                      tone: settings.isDiscoverable
                          ? BadgeTone.ok
                          : BadgeTone.muted,
                      label: settings.isDiscoverable ? 'Online' : 'Hidden',
                      pulse: settings.isDiscoverable,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            Entrance(
              index: 1,
              child: Text(
                'Move a file',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: p.textStrong,
                  height: 1.1,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Entrance(
              index: 1,
              child: Text(
                'Pick files to send, or stay open to receive.',
                style: TextStyle(fontSize: 13.5, color: p.textMuted),
              ),
            ),
            const SizedBox(height: 16),

            Entrance(
              index: 2,
              child: Row(
                children: [
                  Expanded(
                    child: _BigAction(
                      title: 'Send',
                      subtitle: 'Pick files',
                      icon: Icons.arrow_upward_rounded,
                      filled: true,
                      onTap: () => ShareActions.pickFilesToSend(context, ref),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _BigAction(
                      title: 'Receive',
                      subtitle: 'Show my device',
                      icon: Icons.arrow_downward_rounded,
                      filled: false,
                      onTap: () => showReceiveSheet(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            if (activeCount > 0) ...[
              Entrance(
                index: 3,
                child: _ActiveStrip(
                  count: activeCount,
                  transferring: transferringCount,
                  onTap: () => context.go('/transfer'),
                ),
              ),
              const SizedBox(height: 12),
            ],

            const SizedBox(height: 12),
            Entrance(
              index: 3,
              child: Text(
                'EXPLORE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: p.textMuted,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Entrance(
              index: 4,
              child: Row(
                children: [
                  Expanded(
                    child: _MiniTile(
                      title: 'Devices',
                      subtitle: devicesCount > 0
                          ? '$devicesCount nearby'
                          : 'Find peers',
                      icon: Icons.radar,
                      onTap: () => context.go('/devices'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MiniTile(
                      title: 'History',
                      subtitle: historyCount > 0
                          ? '$historyCount transfers'
                          : 'Empty',
                      icon: Icons.history_rounded,
                      onTap: () => context.go('/history'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Entrance(
              index: 5,
              child: Row(
                children: [
                  Expanded(
                    child: _MiniTile(
                      title: 'Share Link',
                      subtitle: 'No app needed',
                      icon: Icons.add_link,
                      onTap: () => context.go('/link'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MiniTile(
                      title: 'Clips',
                      subtitle: 'Received texts',
                      icon: Icons.content_paste_go,
                      onTap: () => context.go('/clips'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _BigAction extends StatefulWidget {
  const _BigAction({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.filled,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool filled;
  final VoidCallback onTap;

  @override
  State<_BigAction> createState() => _BigActionState();
}

class _BigActionState extends State<_BigAction> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final filled = widget.filled;
    final reduce = Motion.reduced(context);

    return Semantics(
      button: true,
      label: '${widget.title}. ${widget.subtitle}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed && !reduce ? 0.97 : 1.0,
            duration: const Duration(milliseconds: 120),
            curve: Motion.easeOut,
            child: Container(
              height: 132,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: filled
                    ? LinearGradient(
                        colors: [p.azureBright, p.cyan],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                color: filled ? null : p.glassBgStrong,
                borderRadius: BorderRadius.circular(20),
                border: filled ? null : Border.all(color: p.glassStroke),
                boxShadow: filled
                    ? [
                        BoxShadow(
                          color: p.azure.withValues(alpha: 0.35),
                          blurRadius: 28,
                          spreadRadius: -8,
                          offset: const Offset(0, 10),
                        ),
                      ]
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: filled
                          ? Colors.white.withValues(alpha: 0.18)
                          : p.glassTintAzure,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      widget.icon,
                      size: 22,
                      color: filled ? p.textOnAccent : p.azureBright,
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: TextStyle(
                          color: filled ? p.textOnAccent : p.textStrong,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        widget.subtitle,
                        style: TextStyle(
                          color: filled
                              ? p.textOnAccent.withValues(alpha: 0.8)
                              : p.textMuted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveStrip extends StatelessWidget {
  const _ActiveStrip({
    required this.count,
    required this.transferring,
    required this.onTap,
  });

  final int count;
  final int transferring;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = transferring > 0
        ? '$transferring transferring now'
        : '$count active connection${count == 1 ? '' : 's'}';
    return GlassCard(
      glow: GlassGlow.cyan,
      interactive: true,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Icon(Icons.swap_vert_rounded, color: p.cyan, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'In progress',
                  style: TextStyle(
                    color: p.textStrong,
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  label,
                  style: TextStyle(color: p.textMuted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: p.textFaint, size: 20),
        ],
      ),
    );
  }
}

class _MiniTile extends StatelessWidget {
  const _MiniTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: '$title. $subtitle',
      child: GlassCard(
        interactive: true,
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: p.glassBgStrong,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: p.glassStroke),
              ),
              child: Icon(icon, color: p.azureBright, size: 19),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: p.textStrong,
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: TextStyle(color: p.textMuted, fontSize: 11.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
