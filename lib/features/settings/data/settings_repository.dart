import 'dart:math';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../domain/entities/app_settings.dart';
import '../../../core/utils/logger.dart';

const String _tag = 'SettingsRepo';
const String _fileName = 'droid_settings.json';

class SettingsRepository {
  AppSettings? _cached;

  Future<AppSettings> load() async {
    if (_cached != null) return _cached!;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_fileName');
      if (!await file.exists()) {
        _cached = await _resolveInitialSettings();
        return _cached!;
      }
      final contents = await file.readAsString();
      final json = jsonDecode(contents) as Map<String, dynamic>;
      final deviceId = json['deviceId'] as String? ?? '';
      final trusted =
          (json['trustedDevices'] as List?)?.cast<String>() ?? const <String>[];
      final pins =
          (json['pinnedCertificates'] as Map?)?.map(
            (k, v) => MapEntry(k.toString(), v.toString()),
          ) ??
          const <String, String>{};

      var loaded = AppSettings(
        deviceName:
            json['deviceName'] as String? ?? AppSettings.initial.deviceName,
        saveDirectory:
            json['saveDirectory'] as String? ??
            AppSettings.initial.saveDirectory,
        isDiscoverable:
            json['isDiscoverable'] as bool? ??
            AppSettings.initial.isDiscoverable,
        fontSize:
            (json['fontSize'] as num?)?.toDouble() ??
            AppSettings.initial.fontSize,
        connectionPin:
            json['connectionPin'] as String? ??
            AppSettings.initial.connectionPin,
        deviceId: deviceId,
        trustedDevices: trusted,
        pinnedCertificates: pins,
        clipboardSyncEnabled:
            json['clipboardSyncEnabled'] as bool? ??
            AppSettings.initial.clipboardSyncEnabled,
        clipboardAutoApply:
            json['clipboardAutoApply'] as bool? ??
            AppSettings.initial.clipboardAutoApply,
        themeMode: _parseThemeMode(json['themeMode']),
      );

      // Self-heal: generate a unique device ID if missing from existing json.
      if (loaded.deviceId.isEmpty) {
        loaded = loaded.copyWith(deviceId: _generateUniqueId());
        await save(loaded);
      }

      _cached = loaded;
      return _cached!;
    } catch (e) {
      Logger.warning(_tag, 'Failed to load settings, using defaults', '$e');
      // A corrupt/unreadable file must still yield a usable identity: without
      // a deviceId, advertising and the trusted-devices feature silently
      // break. Resolve proper defaults but DON'T persist them here — if the
      // failure was transient, overwriting would destroy the real settings.
      // The next user-triggered save writes them out naturally.
      try {
        _cached = await _resolveInitialSettings();
        return _cached!;
      } catch (_) {
        return AppSettings.initial;
      }
    }
  }

  /// Builds the first-launch settings with a device name derived from the
  /// machine hostname and a save directory resolved to a real platform path.
  ThemeMode _parseThemeMode(dynamic value) {
    switch (value) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<AppSettings> _resolveInitialSettings() async {
    return AppSettings.initial.copyWith(
      deviceName: _defaultDeviceName(),
      saveDirectory: await _defaultSaveDirectory(),
      deviceId: _generateUniqueId(),
    );
  }

  String _generateUniqueId() {
    final rand = Random();
    const chars = '0123456789abcdef';
    final buffer = StringBuffer();
    for (int i = 0; i < 16; i++) {
      buffer.write(chars[rand.nextInt(16)]);
    }
    return buffer.toString();
  }

  String _defaultDeviceName() {
    try {
      final host = Platform.localHostname.trim();
      // Android/iOS report 'localhost' (or nothing) rather than a real
      // hostname, so fall back to a platform label peers can recognize.
      if (host.isNotEmpty && host.toLowerCase() != 'localhost') return host;
    } catch (_) {}
    if (Platform.isAndroid) return 'Android Device';
    if (Platform.isIOS) return 'iOS Device';
    return AppSettings.initial.deviceName;
  }

  Future<String> _defaultSaveDirectory() async {
    try {
      Directory? dir;
      if (Platform.isAndroid) {
        dir = await getExternalStorageDirectory();
      } else {
        dir = await getDownloadsDirectory();
      }
      dir ??= await getApplicationDocumentsDirectory();
      return '${dir.path}${Platform.pathSeparator}DROID';
    } catch (e) {
      Logger.warning(_tag, 'Failed to resolve save directory', '$e');
      return AppSettings.initial.saveDirectory;
    }
  }

  Future<void> save(AppSettings settings) async {
    _cached = settings;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_fileName');
      final json = {
        'deviceName': settings.deviceName,
        'saveDirectory': settings.saveDirectory,
        'isDiscoverable': settings.isDiscoverable,
        'fontSize': settings.fontSize,
        'connectionPin': settings.connectionPin,
        'deviceId': settings.deviceId,
        'trustedDevices': settings.trustedDevices,
        'pinnedCertificates': settings.pinnedCertificates,
        'clipboardSyncEnabled': settings.clipboardSyncEnabled,
        'clipboardAutoApply': settings.clipboardAutoApply,
        'themeMode': settings.themeMode.name,
      };
      await file.writeAsString(jsonEncode(json));
    } catch (e, st) {
      Logger.error(_tag, 'Failed to save settings', e, st);
    }
  }
}
