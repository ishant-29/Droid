class AppConstants {
  /// User-facing product name. Wire/protocol identifiers (mDNS service type
  /// `_localshare._tcp`, save folder `DROID`, firewall rule names,
  /// settings/history file names) are intentionally left unchanged so old
  /// versions keep interoperating and user data stays found.
  static const String appName = 'Droid';
  static const int defaultPort = 8080;

  /// Port for the browser-facing "share via link" HTTP server. Kept fixed so
  /// the Windows firewall rule can cover it; falls back to ephemeral if busy.
  static const int linkSharePort = 8090;
  static const String protocolMagicNumber = 'DRID';

  /// App version shown in the UI. Keep in sync with the `version:` field in
  /// pubspec.yaml (the part before the `+build` suffix).
  static const String appVersion = '1.0.0';

  // UI Constants
  static const double defaultPadding = 16.0;
  static const double defaultSpacing = 8.0;
  static const double borderRadius = 12.0;

  AppConstants._();
}
