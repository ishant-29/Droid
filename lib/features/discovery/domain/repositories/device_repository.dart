import '../../domain/entities/device.dart';

abstract class DeviceRepository {
  Future<void> startScanning();
  Future<void> stopScanning();
  bool get isScanning;
  List<Device> get devices;
  Stream<Device> get onDeviceDiscovered;
}
