import 'package:droid/features/transfer/domain/services/transfer_service.dart';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:droid/app.dart';
import 'package:droid/core/router/app_router.dart';
import 'package:droid/features/transfer/domain/entities/transfer_session.dart';
import 'package:droid/features/transfer/domain/repositories/transfer_repository.dart';
import 'package:droid/features/transfer/presentation/providers/transfer_provider.dart';
import 'package:droid/features/settings/data/settings_repository.dart';
import 'package:droid/features/settings/domain/entities/app_settings.dart';
import 'package:droid/features/settings/presentation/providers/settings_provider.dart';

class _FakeTransferRepository implements TransferRepository {
  final StreamController<List<TransferSession>> _ctrl =
      StreamController<List<TransferSession>>.broadcast();
  final List<String> accepted = <String>[];
  final List<String> rejected = <String>[];
  List<TransferSession> _sessions = const <TransferSession>[];

  void emit(List<TransferSession> s) {
    _sessions = s;
    _ctrl.add(s);
  }

  void close() => _ctrl.close();

  @override
  Stream<List<TransferSession>> get sessionStream => _ctrl.stream;
  @override
  List<TransferSession> get sessions => _sessions;

  @override
  Future<void> acceptConnection(String id) async => accepted.add(id);
  @override
  Future<void> rejectConnection(String id) async => rejected.add(id);
  @override
  Future<void> closeConnection(String id) async {}
  @override
  Future<String> connect({
    required String peerName,
    required String peerIp,
    required int peerPort,
    String pin = '',
    String deviceId = '',
  }) async => 's';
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
  void removeSession(String sessionId) {}
  @override
  Stream<ClipboardEvent> get clipboardEvents => const Stream.empty();
  @override
  Future<void> sendClipboard({
    required String sessionId,
    required String content,
  }) async {}
}

class _FakeSettingsRepo extends SettingsRepository {
  AppSettings _settings;
  _FakeSettingsRepo(this._settings);
  @override
  Future<AppSettings> load() async => _settings;
  @override
  Future<void> save(AppSettings settings) async => _settings = settings;
}

TransferSession _incoming(
  String id, {
  String peerId = '',
  String status = 'pending',
}) => TransferSession(
  id: id,
  peerName: 'Peer',
  peerIp: '10.0.0.2',
  peerPort: 7000,
  direction: 'incoming',
  status: status,
  peerId: peerId,
);

void main() {
  _FakeTransferRepository? repo;

  setUp(() {
    repo = _FakeTransferRepository();
    AppRouter.router.go('/');
  });

  tearDown(() => repo?.close());

  Future<void> pumpApp(
    WidgetTester tester,
    AppSettings settings,
    _FakeTransferRepository repo,
  ) async {
    final scope = ProviderScope(
      overrides: [
        transferProvider.overrideWith((ref) => TransferNotifier(repo, ref)),
        settingsRepositoryProvider.overrideWithValue(
          _FakeSettingsRepo(settings),
        ),
      ],
      child: const LocalShareApp(),
    );
    await tester.pumpWidget(scope);
    final element = tester.element(find.byType(LocalShareApp));
    final container = ProviderScope.containerOf(element);
    await container.read(settingsProvider.notifier).load();
    await tester.pump();
  }

  Future<void> flush(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  testWidgets(
    'auto-accepts incoming connection from trusted device and redirects',
    (tester) async {
      final settings = AppSettings.initial.copyWith(
        deviceId: 'my-device-id',
        trustedDevices: ['trusted-peer-123'],
      );
      await pumpApp(tester, settings, repo!);

      // Emit connection request from trusted device
      repo!.emit([_incoming('s1', peerId: 'trusted-peer-123')]);
      await flush(tester);

      // Verify connection accepted without showing dialog
      expect(repo!.accepted, <String>['s1']);
      expect(find.text('Incoming Connection'), findsNothing);
    },
  );

  testWidgets('shows dialog prompt for untrusted device', (tester) async {
    final settings = AppSettings.initial.copyWith(
      deviceId: 'my-device-id',
      trustedDevices: ['other-peer'],
    );
    await pumpApp(tester, settings, repo!);

    // Emit connection request from untrusted device
    repo!.emit([_incoming('s1', peerId: 'untrusted-peer-456')]);
    await flush(tester);

    // Verify dialog prompt is shown
    expect(repo!.accepted, isEmpty);
    expect(find.text('Incoming Connection'), findsOneWidget);
    expect(find.text('Always accept from this device'), findsOneWidget);
  });
}
