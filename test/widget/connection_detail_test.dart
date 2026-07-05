import 'package:droid/features/transfer/domain/services/transfer_service.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:droid/core/router/app_router.dart';
import 'package:droid/features/transfer/domain/entities/session_file.dart';
import 'package:droid/features/transfer/domain/entities/transfer_session.dart';
import 'package:droid/features/transfer/domain/repositories/transfer_repository.dart';
import 'package:droid/features/transfer/presentation/providers/transfer_provider.dart';
import 'package:droid/features/transfer/presentation/screens/connection_detail_screen.dart';
import 'package:droid/features/transfer/presentation/screens/transfer_screen.dart';
import 'package:droid/app.dart';

/// Drives [transferProvider] via the real [TransferNotifier]; `emit` pushes a
/// session list through the stream the notifier listens to.
class _FakeRepo implements TransferRepository {
  final StreamController<List<TransferSession>> _ctrl =
      StreamController<List<TransferSession>>.broadcast();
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
  Future<void> acceptConnection(String id) async {}
  @override
  Future<void> rejectConnection(String id) async {}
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

TransferSession _session(
  String id, {
  required String direction,
  required String status,
  List<SessionFile> files = const [],
}) => TransferSession(
  id: id,
  peerName: 'Peer',
  peerIp: '10.0.0.2',
  peerPort: 7000,
  direction: direction,
  status: status,
  files: files,
);

SessionFile _file(String name, String dir, {int size = 100}) => SessionFile(
  fileName: name,
  fileSize: size,
  direction: dir,
  status: 'completed',
  timestamp: DateTime(2026, 1, 1, 10, 0),
);

void main() {
  late _FakeRepo repo;

  setUp(() => repo = _FakeRepo());
  tearDown(() => repo.close());

  // Avoid pumpAndSettle: BackgroundCanvas / badges / progress bar run tickers.
  Future<void> flush(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  Widget scoped(Widget child) => ProviderScope(
    overrides: [
      transferProvider.overrideWith((ref) => TransferNotifier(repo, ref)),
    ],
    child: child,
  );

  testWidgets('Send File button shows for an incoming alive connection', (
    tester,
  ) async {
    await tester.pumpWidget(scoped(const MaterialApp(home: TransferScreen())));
    await tester.pump();
    repo.emit([_session('s1', direction: 'incoming', status: 'accepted')]);
    await flush(tester);

    // The receiver can now send too — the gate on incoming connections is gone.
    expect(find.text('Send File'), findsOneWidget);
    expect(find.text('Disconnect'), findsOneWidget);
  });

  testWidgets(
    'detail view lists sent and received files with direction icons',
    (tester) async {
      await tester.pumpWidget(
        scoped(
          const MaterialApp(home: ConnectionDetailScreen(sessionId: 's1')),
        ),
      );
      await tester.pump();
      repo.emit([
        _session(
          's1',
          direction: 'incoming',
          status: 'accepted',
          files: [
            _file('recv.bin', 'received'),
            _file('sent.bin', 'sent', size: 200),
          ],
        ),
      ]);
      await flush(tester);

      expect(find.text('Peer'), findsOneWidget);
      expect(find.text('recv.bin'), findsOneWidget);
      expect(find.text('sent.bin'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_upward), findsOneWidget); // sent
      expect(find.byIcon(Icons.arrow_downward), findsOneWidget); // received
      expect(find.text('Files'), findsOneWidget);
    },
  );

  testWidgets('detail view shows a closed state when the session is gone', (
    tester,
  ) async {
    await tester.pumpWidget(
      scoped(
        const MaterialApp(home: ConnectionDetailScreen(sessionId: 'missing')),
      ),
    );
    await flush(tester);

    expect(find.text('Connection closed'), findsOneWidget);
  });
  testWidgets('tapping a connection card opens its detail view', (
    tester,
  ) async {
    AppRouter.router.go('/transfer');
    await tester.pumpWidget(scoped(const LocalShareApp()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    repo.emit([
      _session(
        's1',
        direction: 'incoming',
        status: 'accepted',
        files: [_file('recv.bin', 'received')],
      ),
    ]);
    await flush(tester);

    // Tap the card body (the peer name is not a button) to drill in.
    await tester.tap(find.text('Peer'));
    await flush(tester);

    expect(find.text('Connection'), findsOneWidget); // detail AppBar title
    expect(find.text('recv.bin'), findsOneWidget);
  });
}
