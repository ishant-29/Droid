import 'dart:io';
import 'package:flutter/services.dart';

class ForegroundService {
  static const _channel = MethodChannel('com.example.droid/foreground_service');

  static bool get _isAndroid => Platform.isAndroid;

  static Future<void> start() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('startService');
    } catch (_) {}
  }

  static Future<void> update({String status = 'Transferring...'}) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('updateService', {'status': status});
    } catch (_) {}
  }

  static Future<void> stop() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('stopService');
    } catch (_) {}
  }
}
