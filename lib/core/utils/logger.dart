import 'package:flutter/foundation.dart';

class Logger {
  static void info(String tag, String message) {
    debugPrint('[INFO][$tag] $message');
  }

  static void warning(String tag, String message, [Object? error]) {
    debugPrint('[WARN][$tag] $message');
    if (error != null) {
      debugPrint('  Context: $error');
    }
  }

  static void error(
    String tag,
    String message, [
    Object? error,
    StackTrace? stack,
  ]) {
    debugPrint('[ERROR][$tag] $message');
    if (error != null) {
      debugPrint('  Error: $error');
    }
    if (stack != null) {
      debugPrint('  Stack: ${stack.toString().split('\n').take(4).join('\n')}');
    }
  }
}
