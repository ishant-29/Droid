import 'package:flutter/services.dart';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/utils/motion.dart';
import '../../../../core/widgets/ls_scaffold.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/radar_pulse.dart';
import '../providers/discovery_provider.dart';
import '../../domain/entities/device.dart';
import '../../../transfer/presentation/providers/transfer_provider.dart';

class DevicesScreen extends ConsumerStatefulWidget {
  const DevicesScreen({super.key});

  @override
  ConsumerState<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends ConsumerState<DevicesScreen> {
  bool _showManual = false;
  late final TextEditingController _ipController;
  late final TextEditingController _portController;

  @override
  void initState() {
    super.initState();
    _ipController = TextEditingController();
    _portController = TextEditingController(
      text: '${AppConstants.defaultPort}',
    );

    ref.read(localIpProvider.future).then((ip) {
      if (!mounted) return;
      final prefix = _subnetPrefix(ip);
      if (prefix != null && _ipController.text.isEmpty) {
        _ipController.text = prefix;
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(discoveryProvider.notifier).startScanning();
    });
  }

  String? _subnetPrefix(String ip) {
    if (ip.isEmpty || ip.startsWith('127.') || ip.startsWith('169.254')) {
      return null;
    }
    final parts = ip.split('.');
    if (parts.length != 4) return null;
    return '${parts[0]}.${parts[1]}.${parts[2]}.';
  }

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(discoveryProvider);
    final pendingFiles = ref.watch(pendingFilesProvider);

    return LsScaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Nearby Devices',
          style: TextStyle(
            color: p.textStrong,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh_outlined, color: p.textStrong),
            tooltip: 'Rescan',
            onPressed: () =>
                ref.read(discoveryProvider.notifier).refreshDiscovery(),
          ),
          if (state.error != null)
            IconButton(
              icon: Icon(Icons.error_outline, color: p.error),
              tooltip: state.error,
              onPressed: () => _showErrorDialog(context, state.error!),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Column(
          children: [
            if (pendingFiles.isNotEmpty) ...[
              GlassCard(
                glow: GlassGlow.cyan,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(Icons.share, color: p.cyan, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Select a device to send ${pendingFiles.length} file(s)',
                        style: TextStyle(
                          color: p.textStrong,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          ref.read(pendingFilesProvider.notifier).clear(),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'CANCEL',
                        style: TextStyle(
                          color: p.error,
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            Center(
              child: Column(
                children: [
                  SizedBox(
                    width: 320,
                    height: 320,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        RadarPulse(
                          size: 130,
                          scanning: state.isScanning,
                          color: p.cyan,
                        ),
                        ...List.generate(state.devices.length, (index) {
                          final device = state.devices[index];
                          final count = state.devices.length;
                          final angle =
                              (2 * math.pi / count) * index - (math.pi / 2);
                          const radius = 100.0;
                          final x = 160.0 + radius * math.cos(angle) - 37.5;
                          final y = 160.0 + radius * math.sin(angle) - 37.5;
                          return Positioned(
                            left: x,
                            top: y,
                            child: Entrance(
                              key: ValueKey('radar_${device.id}'),
                              index: index,
                              slideY: 0,
                              scaleFrom: 0.4,
                              duration: const Duration(milliseconds: 420),
                              child: _buildRadialDeviceNode(context, device),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    state.isScanning
                        ? 'Scanning…'
                        : state.devices.isNotEmpty
                        ? 'Nearby Devices'
                        : 'No devices found',
                    style: TextStyle(
                      color: p.textStrong,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    state.isScanning
                        ? 'Listening on your WiFi network'
                        : 'Make sure peers are on the same network',
                    style: TextStyle(color: p.textMuted, fontSize: 13),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: !state.isScanning
                          ? LinearGradient(colors: [p.azureBright, p.cyan])
                          : null,
                      color: state.isScanning ? p.glassBgStrong : null,
                      border: state.isScanning
                          ? Border.all(color: p.glassStroke)
                          : null,
                    ),
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        foregroundColor: state.isScanning
                            ? p.textStrong
                            : p.textOnAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () {
                        final notifier = ref.read(discoveryProvider.notifier);
                        if (state.isScanning) {
                          notifier.stopScanning();
                        } else {
                          notifier.startScanning();
                        }
                      },
                      icon: Icon(
                        state.isScanning ? Icons.square : Icons.search,
                        size: 18,
                      ),
                      label: Text(
                        state.isScanning ? 'Stop Scan' : 'Scan for Devices',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _showManual = !_showManual),
                  icon: const Icon(Icons.link, size: 18),
                  label: const Text('Manual'),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: _showManual
                        ? p.glassBgStrong
                        : Colors.transparent,
                    foregroundColor: _showManual ? p.azureBright : p.textStrong,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (_showManual) ...[
              Entrance(
                slideY: -0.04,
                child: GlassCard(
                  tier: GlassTier.strong,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MANUAL CONNECT',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.0,
                          color: p.textMuted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: _ipController,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                color: p.textStrong,
                              ),
                              decoration: InputDecoration(
                                labelText: 'IP Address',
                                hintText: '192.168.1.100',
                                prefixIcon: Icon(
                                  Icons.language,
                                  size: 18,
                                  color: p.textMuted,
                                ),
                              ),
                              keyboardType: TextInputType.number,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: _portController,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                color: p.textStrong,
                              ),
                              decoration: InputDecoration(
                                labelText: 'Port',
                                hintText: '8080',
                                prefixIcon: Icon(
                                  Icons.tag,
                                  size: 18,
                                  color: p.textMuted,
                                ),
                              ),
                              keyboardType: TextInputType.number,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        height: 48,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: LinearGradient(
                            colors: [p.azureBright, p.cyan],
                          ),
                        ),
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            foregroundColor: p.textOnAccent,
                          ),
                          onPressed: () {
                            final ip = _ipController.text.trim();
                            final port =
                                int.tryParse(_portController.text.trim()) ?? 0;
                            // A full dotted-quad is required — the field is
                            // pre-filled with just the subnet prefix.
                            if (InternetAddress.tryParse(ip) == null ||
                                port <= 0 ||
                                port > 65535) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  behavior: SnackBarBehavior.floating,
                                  backgroundColor: p.canvasRaised,
                                  content: Text(
                                    'Enter a valid IP address and port',
                                    style: TextStyle(color: p.textStrong),
                                  ),
                                ),
                              );
                              return;
                            }
                            final device = Device(
                              id: 'manual_$ip',
                              name: ip,
                              ip: ip,
                              port: port,
                              platform: 'Manual',
                              hostname: ip,
                            );
                            _handleDeviceSelection(device);
                          },
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Connect',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              SizedBox(width: 6),
                              Icon(Icons.arrow_forward, size: 16),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],

            if (state.devices.isNotEmpty)
              Column(
                children: List.generate(state.devices.length, (index) {
                  final device = state.devices[index];
                  return Entrance(
                    key: ValueKey('tile_${device.id}'),
                    index: index,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: _buildDeviceTile(context, device),
                    ),
                  );
                }),
              )
            else
              _buildEmptyHelp(context, state.isScanning),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyHelp(BuildContext context, bool scanning) {
    final p = context.palette;
    const steps = <(String, IconData)>[
      (
        'Open ${AppConstants.appName} on the other device',
        Icons.phonelink_ring_outlined,
      ),
      ('Connect both devices to the same Wi‑Fi', Icons.wifi_rounded),
      ('Or connect manually with an IP address', Icons.lan_outlined),
    ];

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: p.glassBgStrong,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.glassStroke),
                ),
                child: Icon(
                  scanning ? Icons.wifi_find_outlined : Icons.wifi_off_rounded,
                  size: 20,
                  color: scanning ? p.cyan : p.textFaint,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  scanning ? 'Still looking…' : 'No devices yet',
                  style: TextStyle(
                    color: p.textStrong,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (final (text, icon) in steps)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 17, color: p.azureBright),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      text,
                      style: TextStyle(
                        color: p.textBody,
                        fontSize: 13.5,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => setState(() => _showManual = true),
              icon: const Icon(Icons.link, size: 18),
              label: const Text('Connect manually'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceTile(BuildContext context, Device device) {
    final p = context.palette;
    final pIcon = _platformIcon(device.platform);

    return GlassCard(
      interactive: true,
      padding: const EdgeInsets.all(12),
      onTap: () {
        HapticFeedback.lightImpact();
        _handleDeviceSelection(device);
      },
      child: Row(
        children: [
          Stack(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.glassBgStrong,
                  border: Border.all(color: p.glassStroke),
                ),
                child: Icon(pIcon, color: p.azureBright, size: 22),
              ),
              Positioned(
                right: 1,
                bottom: 1,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.success,
                    border: Border.all(color: p.canvasRaised, width: 1.5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  device.name,
                  style: TextStyle(
                    color: p.textStrong,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${device.platform} · ${device.ip}:${device.port}',
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 11.5,
                    fontFamily: 'monospace',
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 32,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                minimumSize: Size.zero,
                backgroundColor: p.azure,
                foregroundColor: p.textOnAccent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                _handleDeviceSelection(device);
              },
              child: const Text(
                'Connect',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRadialDeviceNode(BuildContext context, Device device) {
    final p = context.palette;
    final pIcon = _platformIcon(device.platform);

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        _handleDeviceSelection(device);
      },
      child: Tooltip(
        message: '${device.name}\n${device.ip}:${device.port}',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.glassBgStrong,
                    border: Border.all(color: p.glassStroke, width: 1.5),
                  ),
                  child: Icon(pIcon, color: p.azureBright, size: 24),
                ),
                Positioned(
                  right: 2,
                  bottom: 2,
                  child: Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.success,
                      border: Border.all(color: p.canvasRaised, width: 1.5),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: 75,
              child: Text(
                device.name,
                style: TextStyle(
                  color: p.textStrong,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _platformIcon(String platform) {
    final lower = platform.toLowerCase();
    if (lower.contains('windows')) return Icons.laptop;
    if (lower.contains('mac') || lower.contains('apple')) {
      return Icons.desktop_mac;
    }
    if (lower.contains('linux')) return Icons.desktop_windows;
    return Icons.smartphone;
  }

  void _handleDeviceSelection(Device device) {
    final pending = ref.read(pendingFilesProvider);
    if (pending.isNotEmpty) {
      ref.read(pendingFilesProvider.notifier).clear();
      context.push('/transfer', extra: {'device': device, 'files': pending});
    } else {
      context.push('/transfer', extra: {'device': device});
    }
  }

  void _showErrorDialog(BuildContext context, String error) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discovery Error'),
        content: Text(error),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}
