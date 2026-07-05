import 'package:flutter_test/flutter_test.dart';
import 'package:droid/features/settings/domain/entities/app_settings.dart';
import 'package:droid/features/history/domain/entities/transfer_record.dart';
import 'package:droid/features/transfer/domain/entities/transfer_session.dart';
import 'package:droid/features/discovery/domain/entities/device.dart';

void main() {
  group('AppSettings', () {
    test('initial values are correct', () {
      final settings = AppSettings.initial;
      expect(settings.deviceName, 'New Device');
      // Empty = "transfer service picks its platform default directory".
      expect(settings.saveDirectory, '');
      expect(settings.isDiscoverable, true);
      expect(settings.fontSize, 14.0);
      expect(settings.connectionPin, '');
    });

    test('copyWith updates only specified fields', () {
      final settings = AppSettings.initial;
      final updated = settings.copyWith(deviceName: 'MyPhone');
      expect(updated.deviceName, 'MyPhone');
      expect(updated.saveDirectory, settings.saveDirectory);
      expect(updated.fontSize, settings.fontSize);
    });

    test('copyWith connectionPin', () {
      final settings = AppSettings.initial;
      final updated = settings.copyWith(connectionPin: '1234');
      expect(updated.connectionPin, '1234');
      expect(updated.deviceName, settings.deviceName);
    });

    test('equality works', () {
      final a = AppSettings.initial;
      final b = AppSettings.initial;
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
    });

    test('inequality works', () {
      final a = AppSettings.initial;
      final b = AppSettings.initial.copyWith(deviceName: 'Other');
      expect(a, isNot(equals(b)));
    });
  });

  group('Device', () {
    test('constructor sets values', () {
      const device = Device(
        id: 'test-1',
        name: 'TestPhone',
        ip: '192.168.1.10',
        port: 8080,
        platform: 'Android',
        hostname: 'testphone.local',
      );
      expect(device.id, 'test-1');
      expect(device.name, 'TestPhone');
      expect(device.ip, '192.168.1.10');
      expect(device.port, 8080);
      expect(device.platform, 'Android');
      expect(device.hostname, 'testphone.local');
    });

    test('copyWith works', () {
      const device = Device(
        id: 'test-1',
        name: 'TestPhone',
        ip: '192.168.1.10',
        port: 8080,
        platform: 'Android',
      );
      final updated = device.copyWith(port: 9090, name: 'NewName');
      expect(updated.port, 9090);
      expect(updated.name, 'NewName');
      expect(updated.id, device.id);
    });

    test('equality uses id', () {
      const a = Device(id: 'x', name: 'A', ip: '1', port: 1, platform: '');
      const b = Device(id: 'x', name: 'B', ip: '2', port: 2, platform: '');
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
    });
  });

  group('TransferRecord', () {
    test('constructor sets values', () {
      final now = DateTime.now();
      final record = TransferRecord(
        id: 'rec-1',
        fileName: 'test.pdf',
        fileSize: 1024,
        timestamp: now,
        status: 'Completed',
        direction: 'Sent',
        peerName: 'OfficePC',
        peerIp: '192.168.1.20',
      );
      expect(record.id, 'rec-1');
      expect(record.fileName, 'test.pdf');
      expect(record.fileSize, 1024);
      expect(record.timestamp, now);
      expect(record.status, 'Completed');
      expect(record.direction, 'Sent');
      expect(record.peerName, 'OfficePC');
      expect(record.peerIp, '192.168.1.20');
    });

    test('copyWith works', () {
      final now = DateTime.now();
      final record = TransferRecord(
        id: 'rec-1',
        fileName: 'test.pdf',
        fileSize: 1024,
        timestamp: now,
        status: 'Completed',
        direction: 'Sent',
        peerName: 'OfficePC',
        peerIp: '192.168.1.20',
      );
      final updated = record.copyWith(status: 'Failed', fileSize: 2048);
      expect(updated.status, 'Failed');
      expect(updated.fileSize, 2048);
      expect(updated.id, record.id);
    });

    test('equality uses id', () {
      final now = DateTime.now();
      final a = TransferRecord(
        id: 'x',
        fileName: 'a.pdf',
        fileSize: 1,
        timestamp: now,
        status: 'Done',
        direction: 'Sent',
        peerName: 'A',
        peerIp: '1',
      );
      final b = TransferRecord(
        id: 'x',
        fileName: 'b.pdf',
        fileSize: 2,
        timestamp: now,
        status: 'Fail',
        direction: 'Recv',
        peerName: 'B',
        peerIp: '2',
      );
      expect(a, equals(b));
    });
  });

  group('TransferSession', () {
    test('constructor defaults', () {
      const session = TransferSession(
        id: 'sess-1',
        peerName: 'Test',
        peerIp: '10.0.0.1',
        peerPort: 8080,
        direction: 'outgoing',
        status: 'pending',
      );
      expect(session.id, 'sess-1');
      expect(session.fileName, isNull);
      expect(session.fileSize, 0);
      expect(session.bytesTransferred, 0);
      expect(session.progress, 0.0);
      expect(session.speed, 0.0);
      expect(session.etaSeconds, 0);
    });

    test('copyWith updates fields', () {
      const session = TransferSession(
        id: 'sess-1',
        peerName: 'Test',
        peerIp: '10.0.0.1',
        peerPort: 8080,
        direction: 'outgoing',
        status: 'pending',
      );
      final updated = session.copyWith(
        status: 'accepted',
        fileName: 'doc.pdf',
        fileSize: 50000,
      );
      expect(updated.status, 'accepted');
      expect(updated.fileName, 'doc.pdf');
      expect(updated.fileSize, 50000);
      expect(updated.peerName, session.peerName);
    });

    test('equality uses id', () {
      const a = TransferSession(
        id: 'x',
        peerName: 'A',
        peerIp: '1',
        peerPort: 1,
        direction: 'out',
        status: 'ok',
      );
      const b = TransferSession(
        id: 'x',
        peerName: 'B',
        peerIp: '2',
        peerPort: 2,
        direction: 'in',
        status: 'bad',
      );
      expect(a, equals(b));
    });
  });
}
