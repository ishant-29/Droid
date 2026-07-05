import 'dart:io';
import 'package:flutter/services.dart';

/// Acquires an Android [WifiManager.MulticastLock] so the device can receive
/// multicast/broadcast UDP (mDNS uses 224.0.0.251:5353). Without it, Android's
/// WiFi driver silently drops inbound multicast, so the mDNS responder never
/// sees peers' discovery queries and the device stays undiscoverable.
///
/// No-op on non-Android platforms.
class MulticastLock {
  static const _channel = MethodChannel('com.example.droid/multicast');

  static bool get _isAndroid => Platform.isAndroid;

  static Future<void> acquire() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('acquire');
    } catch (_) {}
  }

  static Future<void> release() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('release');
    } catch (_) {}
  }
}
