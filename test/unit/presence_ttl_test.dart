import 'package:fake_async/fake_async.dart';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:droid/features/discovery/data/repositories/device_repository_impl.dart';
import 'package:droid/features/discovery/domain/entities/device.dart';
import 'package:droid/features/discovery/domain/services/discovery_service.dart';

class _FakeDiscoveryService implements DiscoveryService {
  final _ctrl = StreamController<DiscoveredService>.broadcast();
  bool scanning = false;

  @override
  Stream<DiscoveredService> get onServiceDiscovered => _ctrl.stream;
  @override
  bool get isScanning => scanning;
  @override
  bool get isAdvertising => false;

  @override
  Future<void> startAdvertising({
    required String deviceName,
    required int port,
    String platform = 'Unknown',
    String deviceId = '',
  }) async {}

  @override
  Future<void> stopAdvertising() async {}

  @override
  Future<void> startScanning() async {
    scanning = true;
  }

  @override
  Future<void> stopScanning() async {
    scanning = false;
  }

  void emit(String name, String hostname, String id) {
    _ctrl.add(
      DiscoveredService(
        name: name,
        hostname: hostname,
        port: 8080,
        txt: {'id': id, 'platform': 'Android'},
      ),
    );
  }

  void close() => _ctrl.close();
}

void main() {
  test('devices are expired after 15 seconds of inactivity', () {
    fakeAsync((async) {
      final svc = _FakeDiscoveryService();
      final repo = DeviceRepositoryImpl(svc);

      // Start scanning, which launches the 3s TTL timer
      repo.startScanning();
      async.flushMicrotasks();

      final List<List<Device>> notifications = [];
      repo.onDeviceDiscovered.listen((_) {
        notifications.add(repo.devices);
      });

      // 1. Emit device and verify it shows up
      svc.emit('Pixel 8', 'pixel-8.local', 'peer-123');
      async.flushMicrotasks();

      expect(repo.devices.length, 1);
      expect(repo.devices.single.name, 'Pixel 8');
      expect(repo.devices.single.id, 'peer-123');

      // 2. Advance time by 12 seconds (total 12s) — must NOT expire yet
      async.elapse(const Duration(seconds: 12));
      expect(repo.devices.length, 1);

      // 3. Emit again to refresh the "last seen" timestamp
      svc.emit('Pixel 8', 'pixel-8.local', 'peer-123');
      async.flushMicrotasks();

      // 4. Advance time by 12 seconds again (total 24s, but 12s since last seen) — must NOT expire
      async.elapse(const Duration(seconds: 12));
      expect(repo.devices.length, 1);

      // 5. Advance time by another 6 seconds (total 18s since last seen) — must expire!
      async.elapse(const Duration(seconds: 6));

      expect(repo.devices, isEmpty);
      // Verify that listeners got notified of the removal
      expect(notifications.last, isEmpty);

      repo.stopScanning();
      svc.close();
    });
  });
}
