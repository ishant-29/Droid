import 'package:clock/clock.dart';
import 'dart:async';
import '../../domain/entities/device.dart';
import '../../domain/repositories/device_repository.dart';
import '../../domain/services/discovery_service.dart';

class DeviceRepositoryImpl implements DeviceRepository {
  final DiscoveryService _discoveryService;
  final List<Device> _devices = [];
  final Map<String, DateTime> _lastSeen = {};
  StreamSubscription<DiscoveredService>? _subscription;
  StreamController<Device>? _controller;
  Timer? _ttlTimer;
  bool _isScanning = false;

  DeviceRepositoryImpl(this._discoveryService);

  @override
  bool get isScanning => _isScanning;

  @override
  List<Device> get devices => List.unmodifiable(_devices);

  @override
  Stream<Device> get onDeviceDiscovered =>
      (_controller ??= StreamController<Device>.broadcast()).stream;

  @override
  Future<void> startScanning() async {
    if (_isScanning) return;
    _isScanning = true;
    _devices.clear();
    _lastSeen.clear();

    _subscription = _discoveryService.onServiceDiscovered.listen((service) {
      final txtId = service.txt['id'];
      final id = (txtId != null && txtId.isNotEmpty) ? txtId : service.hostname;
      _lastSeen[id] = clock.now();

      final platform = service.txt['platform'] ?? 'Unknown';
      final address = service.address?.address ?? service.hostname;

      final device = Device(
        id: id,
        name: service.name,
        ip: address,
        port: service.port,
        platform: platform,
        hostname: service.hostname,
      );

      final idx = _devices.indexWhere((d) => d.id == id);
      if (idx >= 0) {
        _devices[idx] = device;
      } else {
        _devices.add(device);
      }
      _controller?.add(device);
    });

    _ttlTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      final now = clock.now();
      bool changed = false;
      _lastSeen.removeWhere((id, lastSeen) {
        if (now.difference(lastSeen) > const Duration(seconds: 15)) {
          _devices.removeWhere((d) => d.id == id);
          changed = true;
          return true;
        }
        return false;
      });
      if (changed) {
        _controller?.add(
          const Device(id: 'sync', name: '', ip: '', port: 0, platform: ''),
        );
      }
    });

    await _discoveryService.startScanning();
  }

  @override
  Future<void> stopScanning() async {
    _isScanning = false;
    _ttlTimer?.cancel();
    _ttlTimer = null;
    _subscription?.cancel();
    await _discoveryService.stopScanning();
  }
}
