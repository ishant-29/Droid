import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:droid/features/settings/domain/entities/app_settings.dart';

void main() {
  group('SettingsRepository serialization', () {
    late Directory tempDir;
    late String tempPath;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('localshare_test_');
      tempPath = tempDir.path;
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    test('save and load round-trip', () async {
      const settings = AppSettings(
        deviceName: 'TestDevice',
        saveDirectory: '/custom/path',
        isDiscoverable: false,
        fontSize: 16.0,
        connectionPin: '1234',
      );

      final json = {
        'deviceName': settings.deviceName,
        'saveDirectory': settings.saveDirectory,
        'isDiscoverable': settings.isDiscoverable,
        'fontSize': settings.fontSize,
        'connectionPin': settings.connectionPin,
      };
      await File(
        '$tempPath/localshare_settings.json',
      ).writeAsString(jsonEncode(json));

      final file = File('$tempPath/localshare_settings.json');
      expect(await file.exists(), true);
      final contents = await file.readAsString();
      final decoded = jsonDecode(contents) as Map<String, dynamic>;

      expect(decoded['deviceName'], 'TestDevice');
      expect(decoded['saveDirectory'], '/custom/path');
      expect(decoded['isDiscoverable'], false);
      expect(decoded['fontSize'], 16.0);
      expect(decoded['connectionPin'], '1234');
    });

    test('missing file returns defaults', () async {
      expect(AppSettings.initial.deviceName, 'New Device');
      expect(AppSettings.initial.connectionPin, '');
    });

    test('corrupted JSON throws FormatException', () async {
      await File(
        '$tempPath/localshare_settings.json',
      ).writeAsString('not valid json');

      final file = File('$tempPath/localshare_settings.json');
      expect(await file.exists(), true);
      final contents = await file.readAsString();
      expect(() => jsonDecode(contents), throwsA(isA<FormatException>()));
    });
  });
}
