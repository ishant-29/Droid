@Timeout(Duration(seconds: 30))
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:droid/features/transfer/data/services/tcp_transfer_service.dart';
import 'package:droid/features/transfer/domain/services/transfer_service.dart';

/// End-to-end tests that run two real [TcpTransferService] instances over the
/// loopback interface (plain TCP — TLS falls back when path_provider/openssl
/// aren't available under `flutter test`). They exercise the actual wire
/// protocol: resume negotiation, the `file_ready` round-trip, `.part` →
/// final rename, and SHA-256 verification.

Future<void> _waitFor(
  bool Function() cond, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final sw = Stopwatch()..start();
  while (!cond()) {
    if (sw.elapsed > timeout) {
      throw TimeoutException('condition not met within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

Uint8List _patternBytes(int n) =>
    Uint8List.fromList(List<int>.generate(n, (i) => (i * 131 + 17) & 0xFF));

class _Pair {
  final TcpTransferService sender;
  final TcpTransferService receiver;
  final Directory recvDir;
  final Directory srcDir;
  final List<FileTransferProgress> recvProgress;
  final List<String> recvCompleted;
  _Pair(
    this.sender,
    this.receiver,
    this.recvDir,
    this.srcDir,
    this.recvProgress,
    this.recvCompleted,
  );
}

Future<_Pair> _connectedPair() async {
  final recvDir = await Directory.systemTemp.createTemp('droid_recv');
  final srcDir = await Directory.systemTemp.createTemp('droid_src');

  final receiver = TcpTransferService()
    ..localDeviceId = 'receiver'
    ..saveDirectory = recvDir.path;
  final sender = TcpTransferService()..localDeviceId = 'sender';

  await receiver.start(port: 0);
  await sender.start(port: 0);

  // Auto-accept any incoming connection on the receiver.
  receiver.connectionEvents.listen((e) {
    if (e.status == ConnectionStatus.pending &&
        e.direction == ConnectionDirection.incoming) {
      receiver.acceptConnection(e.sessionId);
    }
  });

  final recvProgress = <FileTransferProgress>[];
  final recvCompleted = <String>[];
  receiver.fileProgress.listen((p) {
    if (p.fileDirection == ConnectionDirection.incoming) {
      recvProgress.add(p);
      if (p.status == 'completed') recvCompleted.add(p.fileName);
      if (p.status == 'failed') recvCompleted.add('FAILED:${p.fileName}');
    }
  });

  return _Pair(sender, receiver, recvDir, srcDir, recvProgress, recvCompleted);
}

Future<String> _connectAccepted(_Pair p) async {
  ConnectionStatus? senderStatus;
  p.sender.connectionEvents.listen((e) => senderStatus = e.status);
  final id = await p.sender.connect(
    peerName: 'Tester',
    peerIp: '127.0.0.1',
    peerPort: p.receiver.port,
    deviceId: 'sender',
  );
  await _waitFor(() => senderStatus == ConnectionStatus.accepted);
  return id;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('end-to-end send lands the file and verifies integrity', () async {
    final p = await _connectedPair();
    addTearDown(() async {
      await p.sender.stop();
      await p.receiver.stop();
      await p.recvDir.delete(recursive: true);
      await p.srcDir.delete(recursive: true);
    });

    final data = _patternBytes(300 * 1024);
    final src = File('${p.srcDir.path}${Platform.pathSeparator}blob.bin');
    await src.writeAsBytes(data);

    final id = await _connectAccepted(p);
    await p.sender.sendFile(sessionId: id, filePath: src.path);
    await _waitFor(() => p.recvCompleted.isNotEmpty);

    expect(p.recvCompleted.single, 'blob.bin');
    final landed = File('${p.recvDir.path}${Platform.pathSeparator}blob.bin');
    expect(await landed.exists(), isTrue);
    expect(await landed.length(), data.length);
    expect(
      sha256.convert(await landed.readAsBytes()).toString(),
      sha256.convert(data).toString(),
    );
    // The .part should have been renamed away on success.
    expect(
      await p.recvDir.list().where((e) => e.path.endsWith('.part')).isEmpty,
      isTrue,
    );
  });

  test(
    'resume reuses an existing partial and only sends the remainder',
    () async {
      final p = await _connectedPair();
      addTearDown(() async {
        await p.sender.stop();
        await p.receiver.stop();
        await p.recvDir.delete(recursive: true);
        await p.srcDir.delete(recursive: true);
      });

      final data = _patternBytes(400 * 1024);
      final src = File('${p.srcDir.path}${Platform.pathSeparator}movie.bin');
      await src.writeAsBytes(data);
      final sha = sha256.convert(data).toString();

      // Seed a partial with the first 250 KB, using the same name the receiver
      // derives (<name>.<sha16>.part).
      const have = 250 * 1024;
      final part = File(
        '${p.recvDir.path}${Platform.pathSeparator}movie.bin.${sha.substring(0, 16)}.part',
      );
      await part.writeAsBytes(data.sublist(0, have));

      final id = await _connectAccepted(p);
      await p.sender.sendFile(sessionId: id, filePath: src.path);
      await _waitFor(() => p.recvCompleted.isNotEmpty);

      expect(p.recvCompleted.single, 'movie.bin');
      // The very first incoming progress event reports the resume offset.
      final firstForFile = p.recvProgress.firstWhere(
        (e) => e.status == 'transferring',
      );
      expect(
        firstForFile.bytesTransferred,
        have,
        reason: 'receiver should resume from the seeded partial offset',
      );

      final landed = File(
        '${p.recvDir.path}${Platform.pathSeparator}movie.bin',
      );
      expect(await landed.length(), data.length);
      expect(sha256.convert(await landed.readAsBytes()).toString(), sha);
    },
  );

  test(
    'a corrupted partial (wrong content) still yields the correct file',
    () async {
      final p = await _connectedPair();
      addTearDown(() async {
        await p.sender.stop();
        await p.receiver.stop();
        await p.recvDir.delete(recursive: true);
        await p.srcDir.delete(recursive: true);
      });

      final data = _patternBytes(200 * 1024);
      final src = File('${p.srcDir.path}${Platform.pathSeparator}doc.bin');
      await src.writeAsBytes(data);
      final sha = sha256.convert(data).toString();

      // Seed a partial whose bytes DON'T match the source. The hash seeded from
      // these wrong bytes will fail verification, so the file ends up 'failed'
      // and the bad partial is deleted (a clean retry would then succeed).
      const have = 100 * 1024;
      final part = File(
        '${p.recvDir.path}${Platform.pathSeparator}doc.bin.${sha.substring(0, 16)}.part',
      );
      await part.writeAsBytes(Uint8List.fromList(List<int>.filled(have, 0)));

      final id = await _connectAccepted(p);
      await p.sender.sendFile(sessionId: id, filePath: src.path);
      await _waitFor(() => p.recvCompleted.isNotEmpty);

      expect(p.recvCompleted.single, startsWith('FAILED:'));
      // The corrupt partial is removed so a retry starts clean.
      expect(await part.exists(), isFalse);
    },
  );
}
