import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:droid/features/transfer/domain/services/transfer_service.dart';
import 'package:droid/features/transfer/presentation/providers/transfer_provider.dart';
import 'package:droid/features/transfer/presentation/providers/receiver_provider.dart';
import 'package:droid/features/discovery/domain/services/discovery_service.dart';
import 'package:droid/features/discovery/presentation/providers/discovery_provider.dart';
import 'package:droid/features/settings/data/settings_repository.dart';
import 'package:droid/features/settings/domain/entities/app_settings.dart';
import 'package:droid/features/settings/presentation/providers/settings_provider.dart';

class _FakeTransferService implements TransferService {
  bool started = false;
  int _port = 0;
  @override
  String requiredPin = '';
  String saveDir = '';
  @override
  set localDeviceId(String id) {}

  @override
  int get port => _port;
  @override
  bool get isRunning => started;
  @override
  bool get isSecure => false;
  @override
  set saveDirectory(String path) => saveDir = path;
  @override
  Stream<ConnectionEvent> get connectionEvents => const Stream.empty();
  @override
  Stream<FileTransferProgress> get fileProgress => const Stream.empty();
  @override
  Future<void> start({int port = 0}) async {
    started = true;
    _port = port == 0 ? 50000 : port;
  }

  @override
  Future<void> stop() async => started = false;
  @override
  Future<String> connect({
    required String peerName,
    required String peerIp,
    required int peerPort,
    String pin = '',
    String deviceId = '',
  }) async => 's';
  @override
  Future<void> acceptConnection(String sessionId) async {}
  @override
  Future<void> rejectConnection(String sessionId) async {}
  @override
  Future<void> closeConnection(String sessionId) async {}
  @override
  Future<void> sendFile({
    required String sessionId,
    required String filePath,
    int batchIndex = 0,
    int batchCount = 0,
    int batchTotalSize = 0,
    int batchTotalBytesTransferred = 0,
    String relativePath = '',
  }) async {}
  @override
  Future<void> cancelFileTransfer(String sessionId) async {}
  @override
  Future<void> pauseFileTransfer(String sessionId) async {}
  @override
  Stream<ClipboardEvent> get clipboardEvents => const Stream.empty();
  @override
  Future<void> sendClipboard({
    required String sessionId,
    required String content,
  }) async {}
}

class _FakeDiscoveryService implements DiscoveryService {
  bool _advertising = false;
  bool _scanning = false;
  int advertiseStarts = 0;
  String? lastName;

  @override
  bool get isAdvertising => _advertising;
  @override
  bool get isScanning => _scanning;

  @override
  Future<void> startAdvertising({
    required String deviceName,
    required int port,
    String platform = 'Unknown',
    String deviceId = '',
  }) async {
    _advertising = true;
    advertiseStarts++;
    lastName = deviceName;
  }

  @override
  Future<void> stopAdvertising() async => _advertising = false;
  @override
  Future<void> startScanning() async => _scanning = true;
  @override
  Future<void> stopScanning() async => _scanning = false;
  @override
  Stream<DiscoveredService> get onServiceDiscovered => const Stream.empty();
}

class _FakeSettingsRepo extends SettingsRepository {
  AppSettings _settings;
  _FakeSettingsRepo(this._settings);
  @override
  Future<AppSettings> load() async => _settings;
  @override
  Future<void> save(AppSettings settings) async => _settings = settings;
}

ProviderContainer _container({
  required _FakeTransferService transfer,
  required _FakeDiscoveryService discovery,
  required AppSettings settings,
}) {
  return ProviderContainer(
    overrides: [
      transferServiceProvider.overrideWithValue(transfer),
      discoveryServiceProvider.overrideWithValue(discovery),
      settingsRepositoryProvider.overrideWithValue(_FakeSettingsRepo(settings)),
      receiverProvider.overrideWith((ref) {
        final n = ReceiverNotifier(
          ref.watch(transferServiceProvider),
          ref.watch(discoveryServiceProvider),
          ref,
          onEnsureFirewall: () async {},
        );
        ref.listen<AppSettings>(settingsProvider, n.onSettingsChanged);
        return n;
      }),
    ],
  );
}

AppSettings _settings({bool discoverable = true, String name = 'TestDev'}) =>
    AppSettings(
      deviceName: name,
      saveDirectory: '/tmp',
      isDiscoverable: discoverable,
      fontSize: 14,
    );

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('receiver starts the server and advertises when discoverable', () async {
    final transfer = _FakeTransferService();
    final discovery = _FakeDiscoveryService();
    final c = _container(
      transfer: transfer,
      discovery: discovery,
      settings: _settings(discoverable: true, name: 'Alice'),
    );
    addTearDown(c.dispose);

    await c.read(settingsProvider.notifier).load();
    await c.read(receiverProvider.notifier).start();

    expect(transfer.started, isTrue);
    expect(discovery.isAdvertising, isTrue);
    expect(discovery.lastName, 'Alice');
    expect(c.read(receiverProvider).running, isTrue);
  });

  test(
    'receiver listens but does not advertise when not discoverable',
    () async {
      final transfer = _FakeTransferService();
      final discovery = _FakeDiscoveryService();
      final c = _container(
        transfer: transfer,
        discovery: discovery,
        settings: _settings(discoverable: false),
      );
      addTearDown(c.dispose);

      await c.read(settingsProvider.notifier).load();
      await c.read(receiverProvider.notifier).start();

      expect(transfer.started, isTrue); // still receiving
      expect(discovery.isAdvertising, isFalse); // just not findable
    },
  );

  test('toggling discoverability on re-applies advertising', () async {
    final transfer = _FakeTransferService();
    final discovery = _FakeDiscoveryService();
    final c = _container(
      transfer: transfer,
      discovery: discovery,
      settings: _settings(discoverable: false),
    );
    addTearDown(c.dispose);

    await c.read(settingsProvider.notifier).load();
    await c.read(receiverProvider.notifier).start();
    expect(discovery.isAdvertising, isFalse);

    await c.read(settingsProvider.notifier).toggleDiscoverability(true);
    await _settle();

    expect(discovery.isAdvertising, isTrue);
  });

  test('the active scan is independent of the receiver/server', () async {
    final transfer = _FakeTransferService();
    final discovery = _FakeDiscoveryService();
    final c = _container(
      transfer: transfer,
      discovery: discovery,
      settings: _settings(),
    );
    addTearDown(c.dispose);

    // Scan without ever starting the receiver.
    await c.read(discoveryProvider.notifier).startScanning();

    expect(discovery.isScanning, isTrue);
    expect(transfer.started, isFalse); // scanning never binds the server
    expect(c.read(discoveryProvider).isScanning, isTrue);

    await c.read(discoveryProvider.notifier).stopScanning();
    expect(discovery.isScanning, isFalse);
  });
}
