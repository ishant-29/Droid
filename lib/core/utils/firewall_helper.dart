import 'dart:convert';
import 'dart:io';
import '../constants/app_constants.dart';

class FirewallHelper {
  static bool get _isWindows => Platform.isWindows;

  /// Adds inbound allow rules so peers can reach this device. Windows makes
  /// per-process firewall decisions, so without these the app's mDNS multicast
  /// (UDP 5353) and incoming transfers (TCP) are silently dropped — making the
  /// device undiscoverable even though its own outbound announcements get out.
  ///
  /// Port-based rules are used (rather than a program rule) so they keep
  /// working across rebuilds and `flutter run`, where the executable path
  /// changes. Requires Administrator; returns false if elevation is declined.
  static Future<bool> tryAddRule() async {
    if (!_isWindows) return false;
    // Removed first so re-running stays idempotent rather than stacking dupes.
    const command =
        'Remove-NetFirewallRule -DisplayName "DROID mDNS" -ErrorAction SilentlyContinue; '
        'Remove-NetFirewallRule -DisplayName "DROID Transfer" -ErrorAction SilentlyContinue; '
        'New-NetFirewallRule -DisplayName "DROID mDNS" -Direction Inbound '
        '-Protocol UDP -LocalPort 5353 -Action Allow -Profile Any '
        '-Description "Allow DROID device discovery (mDNS)"; '
        'New-NetFirewallRule -DisplayName "DROID Transfer" -Direction Inbound '
        '-Protocol TCP -LocalPort ${AppConstants.defaultPort},${AppConstants.linkSharePort} '
        '-Action Allow '
        '-Profile Any -Description "Allow DROID incoming transfers"';
    return _runElevated(command);
  }

  static Future<bool> tryRemoveRule() async {
    if (!_isWindows) return false;
    const command =
        'Remove-NetFirewallRule -DisplayName "DROID mDNS" -ErrorAction SilentlyContinue; '
        'Remove-NetFirewallRule -DisplayName "DROID Transfer" -ErrorAction SilentlyContinue';
    return _runElevated(command);
  }

  static Future<bool> isRuleActive() async {
    if (!_isWindows) return false;
    try {
      // Reading rules doesn't need elevation, so query directly. Single quotes
      // keep the display name intact through the shell hand-off.
      final result = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        "[bool](Get-NetFirewallRule -DisplayName 'DROID mDNS' -ErrorAction SilentlyContinue)",
      ]);
      return result.exitCode == 0 && result.stdout.toString().trim() == 'True';
    } catch (_) {
      return false;
    }
  }

  /// Runs [command] in an elevated PowerShell via UAC. The command is passed as
  /// a Base64 `-EncodedCommand` so its quotes/spaces survive the nested shell
  /// hand-off (a plain `-Command` string gets re-parsed and mangled across the
  /// Start-Process boundary). Returns true if the elevated process exits 0.
  static Future<bool> _runElevated(String command) async {
    try {
      // PowerShell expects UTF-16LE bytes, Base64-encoded.
      final bytes = <int>[];
      for (final unit in command.codeUnits) {
        bytes.add(unit & 0xFF);
        bytes.add((unit >> 8) & 0xFF);
      }
      final encoded = base64.encode(bytes);
      final result = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        'Start-Process powershell -Verb RunAs -Wait -WindowStyle Hidden '
            "-ArgumentList '-NoProfile','-EncodedCommand','$encoded'",
      ]);
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }
}
