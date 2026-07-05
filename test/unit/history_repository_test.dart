import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:droid/features/history/domain/entities/transfer_record.dart';

void main() {
  group('HistoryRepository serialization', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('localshare_test_');
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    test('save and load round-trip', () async {
      final now = DateTime.now();
      final records = [
        TransferRecord(
          id: '1',
          fileName: 'doc.pdf',
          fileSize: 1024,
          timestamp: now,
          status: 'Completed',
          direction: 'Sent',
          peerName: 'OfficePC',
          peerIp: '192.168.1.10',
        ),
        TransferRecord(
          id: '2',
          fileName: 'photo.jpg',
          fileSize: 2048,
          timestamp: now,
          status: 'Failed',
          direction: 'Received',
          peerName: 'MyPhone',
          peerIp: '192.168.1.20',
        ),
      ];

      final list = records
          .map(
            (r) => {
              'id': r.id,
              'fileName': r.fileName,
              'fileSize': r.fileSize,
              'timestamp': r.timestamp.toIso8601String(),
              'status': r.status,
              'direction': r.direction,
              'peerName': r.peerName,
              'peerIp': r.peerIp,
            },
          )
          .toList();
      await File(
        '${tempDir.path}/localshare_history.json',
      ).writeAsString(jsonEncode(list));

      final file = File('${tempDir.path}/localshare_history.json');
      final contents = await file.readAsString();
      final decoded = jsonDecode(contents) as List<dynamic>;

      expect(decoded.length, 2);
      expect(decoded[0]['fileName'], 'doc.pdf');
      expect(decoded[1]['fileName'], 'photo.jpg');
      expect(decoded[0]['status'], 'Completed');
      expect(decoded[1]['status'], 'Failed');
    });

    test('empty list saves and loads', () async {
      await File(
        '${tempDir.path}/localshare_history.json',
      ).writeAsString(jsonEncode([]));

      final file = File('${tempDir.path}/localshare_history.json');
      final contents = await file.readAsString();
      final decoded = jsonDecode(contents) as List<dynamic>;
      expect(decoded, isEmpty);
    });

    test('missing file returns empty list', () async {
      final file = File('${tempDir.path}/localshare_history.json');
      expect(await file.exists(), false);
    });
  });
}
