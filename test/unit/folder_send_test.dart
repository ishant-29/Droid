import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:droid/features/transfer/domain/services/transfer_service.dart';
import 'package:droid/features/transfer/presentation/providers/transfer_provider.dart';

/// Records every sendFile call so we can assert the relative paths a folder
/// send produces.
class _RecordingService implements TransferService {
  final calls =
      <
        ({String filePath, String relativePath, int batchIndex, int batchCount})
      >[];
  final fileCtrl = StreamController<FileTransferProgress>.broadcast(sync: true);
  final connCtrl = StreamController<ConnectionEvent>.broadcast(sync: true);

  @override
  Stream<ConnectionEvent> get connectionEvents => connCtrl.stream;
  @override
  Stream<FileTransferProgress> get fileProgress => fileCtrl.stream;
  @override
  Stream<ClipboardEvent> get clipboardEvents => const Stream.empty();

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
  Future<void> cancelFileTransfer(String sessionId) async {}
  @override
  Future<void> pauseFileTransfer(String sessionId) async {}
  @override
  Future<void> sendClipboard({
    required String sessionId,
    required String content,
  }) async {}

  @override
  Future<void> sendFile({
    required String sessionId,
    required String filePath,
    int batchIndex = 0,
    int batchCount = 0,
    int batchTotalSize = 0,
    int batchTotalBytesTransferred = 0,
    String relativePath = '',
  }) async {
    calls.add((
      filePath: filePath,
      relativePath: relativePath,
      batchIndex: batchIndex,
      batchCount: batchCount,
    ));
  }
}

void main() {
  test(
    'sendFolder preserves directory structure under the picked folder name',
    () async {
      final svc = _RecordingService();
      final container = ProviderContainer(
        overrides: [transferServiceProvider.overrideWithValue(svc)],
      );
      addTearDown(() {
        container.dispose();
        svc.fileCtrl.close();
        svc.connCtrl.close();
      });

      // Build a temp folder: myfolder/a.txt and myfolder/sub/b.txt
      final root = await Directory.systemTemp.createTemp('droid_folder_test');
      final folder = Directory('${root.path}${Platform.pathSeparator}myfolder');
      await folder.create();
      await Directory('${folder.path}${Platform.pathSeparator}sub').create();
      await File(
        '${folder.path}${Platform.pathSeparator}a.txt',
      ).writeAsString('aaa');
      await File(
        '${folder.path}${Platform.pathSeparator}sub'
        '${Platform.pathSeparator}b.txt',
      ).writeAsString('bbbbb');
      addTearDown(() => root.delete(recursive: true));

      await container
          .read(transferProvider.notifier)
          .sendFolder(sessionId: 's1', folderPath: folder.path);

      expect(svc.calls.length, 2);
      // Both files belong to one batch of 2.
      expect(svc.calls.every((c) => c.batchCount == 2), isTrue);

      final byName = {
        for (final c in svc.calls)
          c.filePath.split(RegExp(r'[\\/]')).last: c.relativePath,
      };
      expect(byName['a.txt'], 'myfolder');
      expect(byName['sub/b.txt'.split('/').last], 'myfolder/sub');
    },
  );
}
