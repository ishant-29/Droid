import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:droid/features/transfer/data/repositories/transfer_repository_impl.dart';
import 'package:droid/features/transfer/domain/services/transfer_service.dart';

/// Fake service feeding the repository connection/file events directly.
/// Sync broadcast controllers so a `.add` lands in the repo before the next
/// assertion line runs.
class _FakeService implements TransferService {
  final connCtrl = StreamController<ConnectionEvent>.broadcast(sync: true);
  final fileCtrl = StreamController<FileTransferProgress>.broadcast(sync: true);

  @override
  Stream<ConnectionEvent> get connectionEvents => connCtrl.stream;
  @override
  Stream<FileTransferProgress> get fileProgress => fileCtrl.stream;

  @override
  int get port => 0;
  @override
  bool get isRunning => false;
  @override
  bool get isSecure => false;
  @override
  String get requiredPin => '';
  @override
  set requiredPin(String pin) {}
  @override
  set saveDirectory(String path) {}
  @override
  set localDeviceId(String id) {}
  @override
  Future<void> start({int port = 0}) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<String> connect({
    required String peerName,
    required String peerIp,
    required int peerPort,
    String pin = '',
    String deviceId = '',
  }) async => 's1';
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

ConnectionEvent _conn(
  String id,
  ConnectionStatus status,
  ConnectionDirection dir,
) => ConnectionEvent(
  sessionId: id,
  peerName: 'Peer',
  peerIp: '10.0.0.2',
  peerPort: 7000,
  status: status,
  direction: dir,
);

FileTransferProgress _prog(
  String id,
  String name,
  String status,
  ConnectionDirection dir, {
  int size = 100,
  int bytes = 0,
  double progress = 0.0,
}) => FileTransferProgress(
  sessionId: id,
  fileName: name,
  fileSize: size,
  bytesTransferred: bytes,
  progress: progress,
  speed: 0,
  etaSeconds: 0,
  status: status,
  fileDirection: dir,
);

void main() {
  late _FakeService svc;
  late TransferRepositoryImpl repo;
  late List<({String dir, String status})> history;

  setUp(() {
    svc = _FakeService();
    repo = TransferRepositoryImpl(svc);
    history = [];
    repo.onTransferComplete =
        (name, size, peerName, peerIp, status, direction, filePath) {
          history.add((dir: direction, status: status));
        };
  });

  tearDown(() {
    repo.dispose();
    svc.connCtrl.close();
    svc.fileCtrl.close();
  });

  ({String dir, String status}) h(String d, String s) => (dir: d, status: s);
  filesOf(String id) => repo.sessions.firstWhere((s) => s.id == id).files;

  void open(String id, ConnectionDirection dir) =>
      svc.connCtrl.add(_conn(id, ConnectionStatus.accepted, dir));

  test('a received file is logged as received via the per-file direction', () {
    open('s1', ConnectionDirection.incoming);
    svc.fileCtrl.add(
      _prog('s1', 'a.bin', 'transferring', ConnectionDirection.incoming),
    );
    svc.fileCtrl.add(
      _prog(
        's1',
        'a.bin',
        'completed',
        ConnectionDirection.incoming,
        bytes: 100,
        progress: 1.0,
      ),
    );

    final files = filesOf('s1');
    expect(files.length, 1);
    expect(files.single.direction, 'received');
    expect(files.single.status, 'completed');
    expect(files.single.fileName, 'a.bin');
    expect(files.single.fileSize, 100);
    expect(history, [h('incoming', 'completed')]);
  });

  test('a file sent back on an incoming connection is logged as sent', () {
    // Connection was opened by the peer (incoming) but THIS device sends a file.
    open('s1', ConnectionDirection.incoming);
    svc.fileCtrl.add(
      _prog('s1', 'reply.txt', 'transferring', ConnectionDirection.outgoing),
    );
    svc.fileCtrl.add(
      _prog(
        's1',
        'reply.txt',
        'completed',
        ConnectionDirection.outgoing,
        bytes: 100,
        progress: 1.0,
      ),
    );

    expect(filesOf('s1').single.direction, 'sent');
    // History label derives from the file's direction, not the connection's.
    expect(history, [h('outgoing', 'completed')]);
  });

  test('duplicate terminal events collapse to a single log entry', () {
    open('s1', ConnectionDirection.incoming);
    svc.fileCtrl.add(
      _prog('s1', 'a.bin', 'transferring', ConnectionDirection.incoming),
    );
    svc.fileCtrl.add(
      _prog(
        's1',
        'a.bin',
        'completed',
        ConnectionDirection.incoming,
        bytes: 100,
        progress: 1.0,
      ),
    );
    svc.fileCtrl.add(
      _prog(
        's1',
        'a.bin',
        'completed',
        ConnectionDirection.incoming,
        bytes: 100,
        progress: 1.0,
      ),
    );

    expect(filesOf('s1').length, 1);
    expect(history.length, 1);
  });

  test('re-sending the same file logs two entries', () {
    open('s1', ConnectionDirection.incoming);
    svc.fileCtrl.add(
      _prog('s1', 'a.bin', 'transferring', ConnectionDirection.outgoing),
    );
    svc.fileCtrl.add(
      _prog(
        's1',
        'a.bin',
        'completed',
        ConnectionDirection.outgoing,
        bytes: 100,
        progress: 1.0,
      ),
    );
    svc.fileCtrl.add(
      _prog('s1', 'a.bin', 'transferring', ConnectionDirection.outgoing),
    );
    svc.fileCtrl.add(
      _prog(
        's1',
        'a.bin',
        'completed',
        ConnectionDirection.outgoing,
        bytes: 100,
        progress: 1.0,
      ),
    );

    expect(filesOf('s1').length, 2);
    expect(history.length, 2);
  });

  test('failed and cancelled transfers are logged with their direction', () {
    open('s1', ConnectionDirection.incoming);
    svc.fileCtrl.add(
      _prog('s1', 'a.bin', 'transferring', ConnectionDirection.outgoing),
    );
    svc.fileCtrl.add(
      _prog('s1', 'a.bin', 'failed', ConnectionDirection.outgoing),
    );
    svc.fileCtrl.add(
      _prog('s1', 'b.bin', 'transferring', ConnectionDirection.incoming),
    );
    svc.fileCtrl.add(
      _prog('s1', 'b.bin', 'cancelled', ConnectionDirection.incoming),
    );

    final files = filesOf('s1');
    expect(files.map((f) => f.status).toList(), ['failed', 'cancelled']);
    expect(files.map((f) => f.direction).toList(), ['sent', 'received']);
  });

  test('two distinct files keep separate entries in arrival order', () {
    open('s1', ConnectionDirection.incoming);
    svc.fileCtrl.add(
      _prog('s1', 'one.bin', 'transferring', ConnectionDirection.incoming),
    );
    svc.fileCtrl.add(
      _prog(
        's1',
        'one.bin',
        'completed',
        ConnectionDirection.incoming,
        bytes: 100,
        progress: 1.0,
      ),
    );
    svc.fileCtrl.add(
      _prog('s1', 'two.bin', 'transferring', ConnectionDirection.outgoing),
    );
    svc.fileCtrl.add(
      _prog(
        's1',
        'two.bin',
        'completed',
        ConnectionDirection.outgoing,
        bytes: 200,
        progress: 1.0,
      ),
    );

    final files = filesOf('s1');
    expect(files.map((f) => f.fileName).toList(), ['one.bin', 'two.bin']);
    expect(files.map((f) => f.direction).toList(), ['received', 'sent']);
  });

  test('the file log survives the accepted event fired after a receive', () {
    open('s1', ConnectionDirection.incoming);
    svc.fileCtrl.add(
      _prog('s1', 'a.bin', 'transferring', ConnectionDirection.incoming),
    );
    svc.fileCtrl.add(
      _prog(
        's1',
        'a.bin',
        'completed',
        ConnectionDirection.incoming,
        bytes: 100,
        progress: 1.0,
      ),
    );
    // _completeFileReceive emits an 'accepted' connection event right after a
    // receive; it must not wipe the freshly-logged file.
    open('s1', ConnectionDirection.incoming);

    final session = repo.sessions.firstWhere((s) => s.id == 's1');
    expect(session.files.length, 1);
    expect(session.status, 'accepted');
  });

  test('a closed connection removes the session', () {
    open('s1', ConnectionDirection.incoming);
    expect(repo.sessions.any((s) => s.id == 's1'), isTrue);
    svc.connCtrl.add(
      _conn('s1', ConnectionStatus.closed, ConnectionDirection.incoming),
    );
    expect(repo.sessions.any((s) => s.id == 's1'), isFalse);
  });
}
