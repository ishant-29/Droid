import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:droid/features/transfer/data/repositories/transfer_repository_impl.dart';
import 'package:droid/features/transfer/domain/services/transfer_service.dart';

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

ConnectionEvent _conn(String id) => ConnectionEvent(
  sessionId: id,
  peerName: 'Peer',
  peerIp: '10.0.0.2',
  peerPort: 7000,
  status: ConnectionStatus.accepted,
  direction: ConnectionDirection.incoming,
);

FileTransferProgress _prog(
  String id,
  String name,
  String status,
  int size,
  int bytes, {
  required int batchIdx,
  required int batchTotal,
  required int batchSize,
  required int batchBytes,
}) => FileTransferProgress(
  sessionId: id,
  fileName: name,
  fileSize: size,
  bytesTransferred: bytes,
  progress: size > 0 ? bytes / size : 0.0,
  speed: 0,
  etaSeconds: 0,
  status: status,
  fileDirection: ConnectionDirection.incoming,
  batchCurrentIndex: batchIdx,
  batchTotalCount: batchTotal,
  batchTotalSize: batchSize,
  batchTotalBytesTransferred: batchBytes,
);

void main() {
  test(
    'repository tracks batch progress fields and appends both files',
    () async {
      final svc = _FakeService();
      final repo = TransferRepositoryImpl(svc);
      addTearDown(() {
        repo.dispose();
        svc.connCtrl.close();
        svc.fileCtrl.close();
      });

      // 1. Establish connection session
      svc.connCtrl.add(_conn('s1'));
      expect(repo.sessions.single.status, 'accepted');

      // 2. Receive first file of batch: 'photo.jpg' (size 100, overall batch size 300)
      svc.fileCtrl.add(
        _prog(
          's1',
          'photo.jpg',
          'transferring',
          100,
          40,
          batchIdx: 1,
          batchTotal: 2,
          batchSize: 300,
          batchBytes: 40,
        ),
      );

      var s = repo.sessions.single;
      expect(s.status, 'transferring');
      expect(s.fileName, 'photo.jpg');
      expect(s.fileSize, 100);
      expect(s.bytesTransferred, 40);
      expect(s.progress, 0.4);
      // Overall progress fields
      expect(s.batchCurrentIndex, 1);
      expect(s.batchTotalCount, 2);
      expect(s.batchTotalSize, 300);
      expect(s.batchTotalBytesTransferred, 40); // 0 + 40

      // Complete first file
      svc.fileCtrl.add(
        _prog(
          's1',
          'photo.jpg',
          'completed',
          100,
          100,
          batchIdx: 1,
          batchTotal: 2,
          batchSize: 300,
          batchBytes: 100,
        ),
      );

      s = repo.sessions.single;
      expect(s.files.length, 1);
      expect(s.files.single.fileName, 'photo.jpg');
      expect(s.files.single.direction, 'received');
      svc.fileCtrl.add(
        _prog(
          's1',
          'notes.txt',
          'transferring',
          200,
          50,
          batchIdx: 2,
          batchTotal: 2,
          batchSize: 300,
          batchBytes: 150,
        ),
      );

      s = repo.sessions.single;
      expect(s.fileName, 'notes.txt');
      expect(s.fileSize, 200);
      expect(s.bytesTransferred, 50);
      expect(s.progress, 0.25);
      expect(s.batchCurrentIndex, 2);
      expect(s.batchTotalBytesTransferred, 150); // 100 + 50

      // Complete second file
      svc.fileCtrl.add(
        _prog(
          's1',
          'notes.txt',
          'completed',
          200,
          200,
          batchIdx: 2,
          batchTotal: 2,
          batchSize: 300,
          batchBytes: 300,
        ),
      );

      s = repo.sessions.single;
      expect(s.files.length, 2);
      expect(s.files.last.fileName, 'notes.txt');
      expect(s.files.last.direction, 'received');
      expect(s.files.last.status, 'completed');
      expect(s.batchTotalBytesTransferred, 300);
    },
  );
}
