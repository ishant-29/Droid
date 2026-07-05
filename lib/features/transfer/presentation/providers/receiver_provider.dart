import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/services/transfer_service.dart';
import '../../data/services/tcp_transfer_service.dart';
import 'transfer_provider.dart';
import '../../../discovery/domain/services/discovery_service.dart';
import '../../../discovery/presentation/providers/discovery_provider.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/foreground_service.dart';
import '../../../../core/utils/firewall_helper.dart';
import '../../../../core/utils/logger.dart';

const String _tag = 'Receiver';

class ReceiverState {
  final bool running;
  final int port;
  final bool advertising;

  const ReceiverState({
    this.running = false,
    this.port = 0,
    this.advertising = false,
  });

  ReceiverState copyWith({bool? running, int? port, bool? advertising}) =>
      ReceiverState(
        running: running ?? this.running,
        port: port ?? this.port,
        advertising: advertising ?? this.advertising,
      );
}

/// Owns the "always-on receiver": the TCP server and mDNS advertising are
/// started at app launch (see main.dart), independent of the Devices screen's
/// active scan. This is what lets a freshly-launched device receive a file
/// while sitting on Home.
class ReceiverNotifier extends StateNotifier<ReceiverState> {
  final TransferService _transfer;
  final DiscoveryService _discovery;
  final Ref _ref;

  /// Overridable in tests so start() never touches the real OS firewall.
  final Future<void> Function()? onEnsureFirewall;
  bool _firewallEnsured = false;

  ReceiverNotifier(
    this._transfer,
    this._discovery,
    this._ref, {
    this.onEnsureFirewall,
  }) : super(const ReceiverState());

  /// Bind the server and begin advertising (if discoverable). Idempotent.
  Future<void> start() async {
    if (state.running) return;
    final settings = _ref.read(settingsProvider);

    await _ensureFirewallRule();

    _transfer.requiredPin = settings.connectionPin;
    _transfer.saveDirectory = settings.saveDirectory;
    _transfer.localDeviceId = settings.deviceId;
    _wireCertificatePinning(settings);

    if (!_transfer.isRunning) {
      try {
        await _transfer.start(port: AppConstants.defaultPort);
      } catch (_) {
        await _transfer.start(port: 0);
      }
    }

    // Keep the OS from killing the process while we listen in the background.
    await ForegroundService.start();

    if (settings.isDiscoverable) {
      await _startAdvertising(settings);
    }

    state = ReceiverState(
      running: true,
      port: _transfer.port,
      advertising: _discovery.isAdvertising,
    );
    Logger.info(
      _tag,
      'Receiver up on port ${_transfer.port}, '
      'discoverable=${settings.isDiscoverable}',
    );
  }

  Future<void> _startAdvertising(AppSettings settings) async {
    try {
      await _discovery.startAdvertising(
        deviceName: settings.deviceName,
        port: _transfer.port,
        platform: Platform.operatingSystem,
        deviceId: settings.deviceId,
      );
    } catch (e, st) {
      Logger.error(_tag, 'Failed to start advertising', e, st);
    }
  }

  /// Certificate pinning lives on the concrete TCP service (test fakes don't
  /// implement it). Trusted devices get their certificate pinned on first
  /// TLS contact; later mismatches are rejected inside the service.
  void _wireCertificatePinning(AppSettings settings) {
    final t = _transfer;
    if (t is! TcpTransferService) return;
    t.pinnedCertificates = Map.of(settings.pinnedCertificates);
    t.onCertificateSeen = (deviceId, certSha256) {
      final s = _ref.read(settingsProvider);
      if (s.trustedDevices.contains(deviceId) &&
          !s.pinnedCertificates.containsKey(deviceId)) {
        _ref
            .read(settingsProvider.notifier)
            .pinCertificate(deviceId, certSha256);
      }
    };
  }

  /// Wired from the provider via ref.listen — keeps PIN current and re-applies
  /// advertising when the device name or discoverability toggle changes.
  void onSettingsChanged(AppSettings? prev, AppSettings next) {
    _transfer.requiredPin = next.connectionPin;
    final t = _transfer;
    if (t is TcpTransferService) {
      t.pinnedCertificates = Map.of(next.pinnedCertificates);
    }
    if (!state.running || prev == null) return;

    final nameChanged = prev.deviceName != next.deviceName;
    final discoverChanged = prev.isDiscoverable != next.isDiscoverable;
    if (discoverChanged || (nameChanged && next.isDiscoverable)) {
      _reapplyAdvertising(next);
    }
  }

  Future<void> _reapplyAdvertising(AppSettings settings) async {
    await _discovery.stopAdvertising();
    if (settings.isDiscoverable) {
      await _startAdvertising(settings);
    }
    if (mounted) {
      state = state.copyWith(advertising: _discovery.isAdvertising);
    }
  }

  Future<void> _ensureFirewallRule() async {
    if (onEnsureFirewall != null) {
      await onEnsureFirewall!();
      return;
    }
    if (!Platform.isWindows || _firewallEnsured) return;
    _firewallEnsured = true;
    try {
      if (!await FirewallHelper.isRuleActive()) {
        await FirewallHelper.tryAddRule();
      }
    } catch (_) {
      // Discovery/receive may still work; never block startup on this.
    }
  }

  Future<void> stop() async {
    await _discovery.stopAdvertising();
    await _transfer.stop();
    await ForegroundService.stop();
    if (mounted) state = const ReceiverState();
  }
}

final receiverProvider = StateNotifierProvider<ReceiverNotifier, ReceiverState>(
  (ref) {
    final transfer = ref.watch(transferServiceProvider);
    final discovery = ref.watch(discoveryServiceProvider);
    final notifier = ReceiverNotifier(transfer, discovery, ref);
    ref.listen<AppSettings>(settingsProvider, notifier.onSettingsChanged);
    return notifier;
  },
);
