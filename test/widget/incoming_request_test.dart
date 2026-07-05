import 'package:droid/features/transfer/domain/services/transfer_service.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:droid/app.dart';
import 'package:droid/core/router/app_router.dart';
import 'package:droid/features/transfer/domain/entities/transfer_session.dart';
import 'package:droid/features/transfer/domain/repositories/transfer_repository.dart';
import 'package:droid/features/transfer/presentation/providers/transfer_provider.dart';

/// In-memory [TransferRepository] driving [transferProvider] without sockets.
/// `emit` pushes a new session list; accept/reject just record the id so tests
/// can assert which notifier method the popup invoked.
class _FakeTransferRepository implements TransferRepository {
  final StreamController<List<TransferSession>> _controller =
      StreamController<List<TransferSession>>.broadcast();
  final List<String> accepted = <String>[];
  final List<String> rejected = <String>[];
  List<TransferSession> _sessions = const <TransferSession>[];

  void emit(List<TransferSession> sessions) {
    _sessions = sessions;
    _controller.add(sessions);
  }

  void close() => _controller.close();

  @override
  Stream<List<TransferSession>> get sessionStream => _controller.stream;

  @override
  List<TransferSession> get sessions => _sessions;

  @override
  Future<void> acceptConnection(String id) async => accepted.add(id);

  @override
  Future<void> rejectConnection(String id) async => rejected.add(id);

  @override
  Future<String> connect({
    required String peerName,
    required String peerIp,
    required int peerPort,
    String pin = '',
    String deviceId = '',
  }) async => 'unused';

  @override
  Future<void> closeConnection(String id) async {}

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

TransferSession _incoming(
  String id, {
  String status = 'pending',
  String direction = 'incoming',
}) => TransferSession(
  id: id,
  peerName: 'Pixel 7',
  peerIp: '192.168.1.50',
  peerPort: 5566,
  direction: direction,
  status: status,
);

void main() {
  late _FakeTransferRepository repo;

  setUp(() {
    repo = _FakeTransferRepository();
    // The router is a static singleton reused across tests; pin it to home so
    // navigation assertions start from a known location.
    AppRouter.router.go('/');
  });

  tearDown(() => repo.close());

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          transferProvider.overrideWith((ref) => TransferNotifier(repo, ref)),
        ],
        child: const LocalShareApp(),
      ),
    );
    // Avoid pumpAndSettle: several screens run continuous tickers.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  // Process a state change plus the dialog enter/exit transition.
  Future<void> flush(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets(
    'pending incoming request shows the popup over the current screen',
    (tester) async {
      await pumpApp(tester);
      repo.emit([_incoming('s1')]);
      await flush(tester);

      expect(find.text('Incoming Connection'), findsOneWidget);
      expect(find.text('Pixel 7'), findsOneWidget);
      expect(find.text('192.168.1.50:5566'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Decline'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Connect'), findsOneWidget);
    },
  );

  testWidgets('Connect accepts the request and navigates to /transfer', (
    tester,
  ) async {
    await pumpApp(tester);
    repo.emit([_incoming('s1')]);
    await flush(tester);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Connect'));
    await flush(tester);

    expect(repo.accepted, <String>['s1']);
    expect(repo.rejected, isEmpty);
    expect(find.text('Incoming Connection'), findsNothing);
    // Landed on the Connections screen (its AppBar title).
    expect(find.text('Connections'), findsOneWidget);
  });

  testWidgets('Decline rejects the request and closes the popup', (
    tester,
  ) async {
    await pumpApp(tester);
    repo.emit([_incoming('s1')]);
    await flush(tester);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Decline'));
    await flush(tester);

    expect(repo.rejected, <String>['s1']);
    expect(repo.accepted, isEmpty);
    expect(find.text('Incoming Connection'), findsNothing);
  });

  testWidgets('the same request never stacks a second dialog', (tester) async {
    await pumpApp(tester);
    repo.emit([_incoming('s1')]);
    await flush(tester);

    // A later state change that still carries the same pending request (plus an
    // ineligible outgoing one) must not open a second dialog.
    repo.emit([
      _incoming('s1'),
      _incoming('s2', direction: 'outgoing', status: 'transferring'),
    ]);
    await flush(tester);

    expect(find.text('Incoming Connection'), findsOneWidget);
  });

  testWidgets('a cancelled/timed-out request auto-dismisses the popup', (
    tester,
  ) async {
    await pumpApp(tester);
    repo.emit([_incoming('s1')]);
    await flush(tester);
    expect(find.text('Incoming Connection'), findsOneWidget);

    // Sender cancels: the session leaves 'pending'.
    repo.emit([_incoming('s1', status: 'cancelled')]);
    await flush(tester);

    expect(find.text('Incoming Connection'), findsNothing);
    // Auto-dismiss is not a rejection.
    expect(repo.rejected, isEmpty);
    expect(repo.accepted, isEmpty);
  });

  testWidgets(
    'a second pending request is queued, then shown after the first',
    (tester) async {
      await pumpApp(tester);
      repo.emit([_incoming('s1'), _incoming('s2')]);
      await flush(tester);

      // Only one dialog at a time — s1 first.
      expect(find.text('Incoming Connection'), findsOneWidget);
      expect(find.text('192.168.1.50:5566'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Decline'));
      await flush(tester);
      expect(repo.rejected, <String>['s1']);

      // s2 surfaces next.
      expect(find.text('Incoming Connection'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Decline'));
      await flush(tester);
      expect(repo.rejected, <String>['s1', 's2']);
      expect(find.text('Incoming Connection'), findsNothing);
    },
  );
}
