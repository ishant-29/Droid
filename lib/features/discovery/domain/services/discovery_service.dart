import 'dart:io';

class DiscoveredService {
  final String name;
  final String hostname;
  final int port;
  final Map<String, String> txt;
  final InternetAddress? address;

  const DiscoveredService({
    required this.name,
    required this.hostname,
    required this.port,
    this.txt = const {},
    this.address,
  });
}

abstract class DiscoveryService {
  /// Be discoverable + answer queries (the "receiver" half). Independent of
  /// scanning so a device can be found without actively looking for peers.
  Future<void> startAdvertising({
    required String deviceName,
    required int port,
    String platform,
    String deviceId,
  });
  Future<void> stopAdvertising();
  bool get isAdvertising;

  /// Actively look for peers (the "scan" half), driven by the Devices screen.
  Future<void> startScanning();
  Future<void> stopScanning();
  bool get isScanning;

  Stream<DiscoveredService> get onServiceDiscovered;
}
