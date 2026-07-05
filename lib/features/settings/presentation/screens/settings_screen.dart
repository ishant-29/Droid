import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/settings_provider.dart';
import '../../../transfer/presentation/providers/transfer_provider.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/di/providers.dart';
import '../../../../core/utils/firewall_helper.dart';
import '../../../../core/utils/motion.dart';
import '../../../../core/utils/tls_certificate.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/widgets/ls_scaffold.dart';
import '../../../../core/widgets/glass_card.dart';

String _fontSizeLabel(double size) {
  if (size <= 12) return 'Small';
  if (size <= 15) return 'Default';
  if (size <= 17) return 'Large';
  return 'Largest';
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final settings = ref.watch(settingsProvider);
    final transferService = ref.watch(transferServiceProvider);
    final appVersion = ref.watch(appVersionProvider);

    final isSecure = transferService.isRunning
        ? transferService.isSecure
        : !TlsCertificate.usePlainTcp;
    final port = transferService.isRunning
        ? transferService.port
        : AppConstants.defaultPort;
    final transportValue = '${isSecure ? 'TCP + TLS' : 'TCP'} · port $port';
    final versionLabel = 'v$appVersion';

    return LsScaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Settings',
          style: TextStyle(
            color: p.textStrong,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        children: [
          const SizedBox(height: 12),

          // Section: Appearance
          _buildSection(
            context,
            title: 'APPEARANCE',
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: p.glassBgStrong,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: p.glassStroke),
                          ),
                          child: Icon(
                            Icons.brightness_6_outlined,
                            color: p.azureBright,
                            size: 17,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Theme',
                          style: TextStyle(
                            color: p.textStrong,
                            fontWeight: FontWeight.w600,
                            fontSize: 14.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.system,
                          label: Text('System'),
                          icon: Icon(Icons.brightness_auto_outlined, size: 16),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.light,
                          label: Text('Light'),
                          icon: Icon(Icons.light_mode_outlined, size: 16),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.dark,
                          label: Text('Dark'),
                          icon: Icon(Icons.dark_mode_outlined, size: 16),
                        ),
                      ],
                      selected: {settings.themeMode},
                      onSelectionChanged: (modes) {
                        if (modes.isNotEmpty) {
                          ref
                              .read(settingsProvider.notifier)
                              .setThemeMode(modes.first);
                        }
                      },
                      style: ButtonStyle(
                        side: WidgetStateProperty.all(
                          BorderSide(color: p.glassStroke),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Section: Device
          _buildSection(
            context,
            title: 'DEVICE',
            children: [
              _buildRow(
                context,
                icon: Icons.tag_outlined,
                label: 'Device Name',
                value: settings.deviceName,
                onTap: () => _showEditDialog(
                  context,
                  title: 'Device Name',
                  initialValue: settings.deviceName,
                  onSave: (val) =>
                      ref.read(settingsProvider.notifier).updateDeviceName(val),
                ),
              ),
              _buildRow(
                context,
                icon: Icons.visibility_outlined,
                label: 'Discoverable',
                value: settings.isDiscoverable ? 'Visible to peers' : 'Hidden',
                last: true,
                child: Switch(
                  value: settings.isDiscoverable,
                  activeThumbColor: p.cyan,
                  activeTrackColor: p.glassTintAzure,
                  inactiveThumbColor: p.textMuted,
                  inactiveTrackColor: p.glassBgStrong,
                  onChanged: (val) => ref
                      .read(settingsProvider.notifier)
                      .toggleDiscoverability(val),
                ),
              ),
            ],
          ),

          // Section: Accessibility
          _buildSection(
            context,
            title: 'ACCESSIBILITY',
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 13, 14, 4),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: p.glassBgStrong,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: p.glassStroke),
                      ),
                      child: Icon(
                        Icons.format_size,
                        color: p.azureBright,
                        size: 17,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Text size',
                        style: TextStyle(
                          color: p.textStrong,
                          fontWeight: FontWeight.w600,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    Text(
                      _fontSizeLabel(settings.fontSize),
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 12,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: Row(
                  children: [
                    Text(
                      'A',
                      style: TextStyle(color: p.textMuted, fontSize: 13),
                    ),
                    Expanded(
                      child: Slider(
                        value: settings.fontSize.clamp(12.0, 20.0),
                        min: 12,
                        max: 20,
                        divisions: 4,
                        activeColor: p.cyan,
                        inactiveColor: p.glassBgStrong,
                        label: _fontSizeLabel(settings.fontSize),
                        onChanged: (v) => ref
                            .read(settingsProvider.notifier)
                            .updateFontSize(v),
                      ),
                    ),
                    Text(
                      'A',
                      style: TextStyle(color: p.textStrong, fontSize: 21),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Section: Security
          _buildSection(
            context,
            title: 'SECURITY',
            children: [
              _buildRow(
                context,
                icon: Icons.lock_outline,
                label: 'Connection PIN',
                value: settings.connectionPin.isEmpty
                    ? 'Not set'
                    : '●' * settings.connectionPin.length,
                last: true,
                onTap: () => _showEditDialog(
                  context,
                  title: 'Connection PIN',
                  initialValue: settings.connectionPin,
                  onSave: (val) => ref
                      .read(settingsProvider.notifier)
                      .updateConnectionPin(val),
                ),
              ),
            ],
          ),

          // Section: Clipboard
          _buildSection(
            context,
            title: 'UNIVERSAL CLIPBOARD',
            children: [
              _buildRow(
                context,
                icon: Icons.assignment_outlined,
                label: 'Sync Clipboard',
                value: settings.clipboardSyncEnabled ? 'Enabled' : 'Disabled',
                child: Switch(
                  value: settings.clipboardSyncEnabled,
                  activeThumbColor: p.cyan,
                  activeTrackColor: p.glassTintAzure,
                  inactiveThumbColor: p.textMuted,
                  inactiveTrackColor: p.glassBgStrong,
                  onChanged: (val) => ref
                      .read(settingsProvider.notifier)
                      .toggleClipboardSync(val),
                ),
              ),
              _buildRow(
                context,
                icon: Icons.paste_outlined,
                label: 'Auto-Apply',
                value: settings.clipboardAutoApply
                    ? 'Set automatically'
                    : 'Ask first',
                last: true,
                child: Switch(
                  value: settings.clipboardAutoApply,
                  activeThumbColor: p.cyan,
                  activeTrackColor: p.glassTintAzure,
                  inactiveThumbColor: p.textMuted,
                  inactiveTrackColor: p.glassBgStrong,
                  onChanged: (val) => ref
                      .read(settingsProvider.notifier)
                      .toggleClipboardAutoApply(val),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Text(
                  'Privacy Note: Clipboards can contain sensitive text like passwords. '
                  'Clipboard sync only broadcasts while active connections are open.',
                  style: TextStyle(color: p.textFaint, fontSize: 11.5),
                ),
              ),
            ],
          ),

          // Section: Storage
          _buildSection(
            context,
            title: 'STORAGE',
            children: [
              _buildRow(
                context,
                icon: Icons.folder_open_outlined,
                label: 'Save Directory',
                value: settings.saveDirectory,
                last: true,
                onTap: () => _showEditDialog(
                  context,
                  title: 'Save Directory',
                  initialValue: settings.saveDirectory,
                  onSave: (val) => ref
                      .read(settingsProvider.notifier)
                      .updateSaveDirectory(val),
                ),
              ),
            ],
          ),

          // Section: Network
          _buildSection(
            context,
            title: 'NETWORK',
            children: [
              if (Platform.isWindows)
                _buildRow(
                  context,
                  icon: Icons.shield_outlined,
                  label: 'Windows Firewall',
                  value: 'Allow incoming connections',
                  onTap: () => _configureFirewall(context),
                ),
              _buildRow(
                context,
                icon: Icons.wifi,
                label: 'Transport',
                value: transportValue,
                last: true,
              ),
            ],
          ),

          const SizedBox(height: 16),
          Center(
            child: Text(
              '${AppConstants.appName} · ${AppConstants.protocolMagicNumber} protocol · $versionLabel',
              style: TextStyle(
                color: p.textFaint,
                fontSize: 11,
                fontFamily: 'monospace',
              ),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required String title,
    required List<Widget> children,
  }) {
    final p = context.palette;
    return Entrance(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: p.textMuted,
              ),
            ),
          ),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(children: children),
          ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }

  Widget _buildRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    bool last = false,
    Widget? child,
    VoidCallback? onTap,
  }) {
    final p = context.palette;
    final rowContent = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: p.glassBgStrong,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: p.glassStroke),
            ),
            child: Icon(icon, color: p.azureBright, size: 17),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: p.textStrong,
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                  ),
                ),
                if (value.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    value,
                    style: TextStyle(
                      color: p.textMuted,
                      fontSize: 12,
                      fontFamily: 'monospace',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          child ??
              (onTap != null
                  ? Icon(Icons.chevron_right, size: 18, color: p.textFaint)
                  : const SizedBox.shrink()),
        ],
      ),
    );

    final itemWithDivider = Column(
      children: [
        rowContent,
        if (!last)
          Padding(
            padding: const EdgeInsets.only(left: 60),
            child: Divider(height: 1, color: p.divider),
          ),
      ],
    );

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: last
              ? const BorderRadius.vertical(bottom: Radius.circular(20))
              : BorderRadius.zero,
          child: itemWithDivider,
        ),
      );
    }

    return itemWithDivider;
  }

  void _configureFirewall(BuildContext context) {
    final p = context.palette;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.canvasRaised,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Firewall Configuration',
          style: TextStyle(color: p.textStrong, fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${AppConstants.appName} needs firewall access to receive incoming connections.',
                style: TextStyle(color: p.textBody, fontSize: 14),
              ),
              const SizedBox(height: 16),
              Text(
                'Option 1: Auto-configure (requires Administrator)',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: p.textStrong,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Click "Auto-Configure" to add a firewall rule automatically.',
                style: TextStyle(fontSize: 12.5, color: p.textMuted),
              ),
              const SizedBox(height: 16),
              Text(
                'Option 2: Manual configuration',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: p.textStrong,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '1. Open Windows Defender Firewall\n'
                '2. Click "Allow an app through firewall"\n'
                '3. Click "Change settings"\n'
                '4. Click "Allow another app"\n'
                '5. Browse and select this app\n'
                '6. Ensure both Private and Public are checked',
                style: TextStyle(
                  fontSize: 12.5,
                  color: p.textMuted,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Close', style: TextStyle(color: p.textMuted)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: p.azure,
              foregroundColor: p.textOnAccent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () async {
              final success = await FirewallHelper.tryAddRule();
              if (ctx.mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: success ? p.success : p.error,
                    content: Text(
                      success
                          ? 'Firewall rule added successfully'
                          : 'Could not add rule. Try running as Administrator or configure manually.',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              }
            },
            icon: const Icon(Icons.shield, size: 16),
            label: const Text(
              'Auto-Configure',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showEditDialog(
    BuildContext context, {
    required String title,
    required String initialValue,
    required ValueChanged<String> onSave,
  }) {
    final p = context.palette;
    final controller = TextEditingController(text: initialValue);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.canvasRaised,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          title,
          style: TextStyle(color: p.textStrong, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: TextStyle(color: p.textStrong),
          decoration: const InputDecoration(hintText: 'Enter new value'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: p.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: p.azure,
              foregroundColor: p.textOnAccent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              onSave(controller.text);
              Navigator.pop(ctx);
            },
            child: const Text(
              'Save',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
