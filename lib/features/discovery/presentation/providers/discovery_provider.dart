import 'dart:async';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/repositories/device_repository_impl.dart';
import '../../data/services/mdns_discovery_service.dart';
import '../../domain/entities/device.dart';
import '../../domain/repositories/device_repository.dart';
import '../../domain/services/discovery_service.dart';

final discoveryServiceProvider = Provider<DiscoveryService>((ref) {
  return MDnsDiscoveryService();
});

final deviceRepositoryProvider = Provider<DeviceRepository>((ref) {
  final service = ref.watch(discoveryServiceProvider);
  return DeviceRepositoryImpl(service);
});

class DiscoveryState {
  final List<Device> devices;
  final bool isScanning;
  final String? error;

  const DiscoveryState({
    this.devices = const [],
    this.isScanning = false,
    this.error,
  });

  DiscoveryState copyWith({
    List<Device>? devices,
    bool? isScanning,
    String? error,
  }) {
    return DiscoveryState(
      devices: devices ?? this.devices,
      isScanning: isScanning ?? this.isScanning,
      error: error,
    );
  }
}

class DiscoveryNotifier extends StateNotifier<DiscoveryState>
    with WidgetsBindingObserver {
  final DeviceRepository _repository;
  StreamSubscription<Device>? _deviceSubscription;

  /// True when a background pause stopped an active scan, so resuming the
  /// app resumes the scan. Mobile-only battery saver — the receiver's mDNS
  /// *advertising* keeps running so the device stays discoverable.
  bool _scanPausedByLifecycle = false;

  DiscoveryNotifier(this._repository) : super(const DiscoveryState()) {
    _deviceSubscription = _repository.onDeviceDiscovered.listen((_) {
      state = state.copyWith(devices: _repository.devices);
    });
    if (Platform.isAndroid || Platform.isIOS) {
      WidgetsBinding.instance.addObserver(this);
    }
  }

  @override
  // ignore: avoid_renaming_method_parameters
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState == AppLifecycleState.paused) {
      if (state.isScanning) {
        _scanPausedByLifecycle = true;
        stopScanning();
      }
    } else if (lifecycleState == AppLifecycleState.resumed) {
      if (_scanPausedByLifecycle) {
        _scanPausedByLifecycle = false;
        startScanning();
      }
    }
  }

  /// Start the active peer scan. The receiver (TCP server + mDNS advertising)
  /// runs independently from app launch, so this only toggles discovery — it
  /// never starts or stops the receiver.
  Future<void> startScanning() async {
    if (state.isScanning) return;
    state = state.copyWith(isScanning: true, devices: [], error: null);
    try {
      await _repository.startScanning();
    } catch (e) {
      state = state.copyWith(isScanning: false, error: e.toString());
    }
  }

  Future<void> refreshDiscovery() async {
    if (state.isScanning) {
      await _repository.stopScanning();
      state = state.copyWith(isScanning: false);
    }
    await startScanning();
  }

  Future<void> stopScanning() async {
    if (!state.isScanning) return;
    try {
      await _repository.stopScanning();
    } finally {
      state = state.copyWith(isScanning: false);
    }
  }

  @override
  void dispose() {
    if (Platform.isAndroid || Platform.isIOS) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _deviceSubscription?.cancel();
    _repository.stopScanning();
    super.dispose();
  }
}

final discoveryProvider =
    StateNotifierProvider<DiscoveryNotifier, DiscoveryState>((ref) {
      final repository = ref.watch(deviceRepositoryProvider);
      return DiscoveryNotifier(repository);
    });

final localIpProvider = FutureProvider<String>((ref) async {
  try {
    final interfaces = await NetworkInterface.list(
      includeLinkLocal: false,
      includeLoopback: false,
      type: InternetAddressType.IPv4,
    );
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (!addr.isLoopback && !addr.address.startsWith('169.254')) {
          return addr.address;
        }
      }
    }
  } catch (_) {}
  // Empty string signals "no routable LAN address" so the UI can say so
  // rather than misleadingly showing a loopback address.
  return '';
});
