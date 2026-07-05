import 'package:flutter/material.dart';

class AppSettings {
  final String deviceName;
  final String saveDirectory;
  final bool isDiscoverable;
  final double fontSize;
  final String connectionPin;
  final String deviceId;
  final List<String> trustedDevices;

  /// Trusted deviceId → pinned TLS certificate SHA-256 (trust-on-first-use).
  final Map<String, String> pinnedCertificates;
  final bool clipboardSyncEnabled;
  final bool clipboardAutoApply;
  final ThemeMode themeMode;

  const AppSettings({
    required this.deviceName,
    required this.saveDirectory,
    required this.isDiscoverable,
    required this.fontSize,
    this.connectionPin = '',
    this.deviceId = '',
    this.trustedDevices = const [],
    this.pinnedCertificates = const {},
    this.clipboardSyncEnabled = false,
    this.clipboardAutoApply = false,
    this.themeMode = ThemeMode.system,
  });

  AppSettings copyWith({
    String? deviceName,
    String? saveDirectory,
    bool? isDiscoverable,
    double? fontSize,
    String? connectionPin,
    String? deviceId,
    List<String>? trustedDevices,
    Map<String, String>? pinnedCertificates,
    bool? clipboardSyncEnabled,
    bool? clipboardAutoApply,
    ThemeMode? themeMode,
  }) {
    return AppSettings(
      deviceName: deviceName ?? this.deviceName,
      saveDirectory: saveDirectory ?? this.saveDirectory,
      isDiscoverable: isDiscoverable ?? this.isDiscoverable,
      fontSize: fontSize ?? this.fontSize,
      connectionPin: connectionPin ?? this.connectionPin,
      deviceId: deviceId ?? this.deviceId,
      trustedDevices: trustedDevices ?? this.trustedDevices,
      pinnedCertificates: pinnedCertificates ?? this.pinnedCertificates,
      clipboardSyncEnabled: clipboardSyncEnabled ?? this.clipboardSyncEnabled,
      clipboardAutoApply: clipboardAutoApply ?? this.clipboardAutoApply,
      themeMode: themeMode ?? this.themeMode,
    );
  }

  static AppSettings get initial => const AppSettings(
    deviceName: 'New Device',
    // Empty means "let the transfer service pick its platform default".
    // (A made-up literal path here used to create a junk C:\downloads\droid
    // folder on Windows when settings resolution failed.)
    saveDirectory: '',
    isDiscoverable: true,
    fontSize: 14.0,
    deviceId: '',
    trustedDevices: [],
    clipboardSyncEnabled: false,
    clipboardAutoApply: false,
    themeMode: ThemeMode.system,
  );

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AppSettings &&
            runtimeType == other.runtimeType &&
            deviceName == other.deviceName &&
            saveDirectory == other.saveDirectory &&
            isDiscoverable == other.isDiscoverable &&
            fontSize == other.fontSize &&
            connectionPin == other.connectionPin &&
            deviceId == other.deviceId &&
            clipboardSyncEnabled == other.clipboardSyncEnabled &&
            clipboardAutoApply == other.clipboardAutoApply &&
            themeMode == other.themeMode &&
            _listEquals(trustedDevices, other.trustedDevices);
  }

  @override
  int get hashCode => Object.hash(
    deviceName,
    saveDirectory,
    isDiscoverable,
    fontSize,
    connectionPin,
    deviceId,
    clipboardSyncEnabled,
    clipboardAutoApply,
    themeMode,
    Object.hashAll(trustedDevices),
  );

  static bool _listEquals(List<String> a, List<String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
