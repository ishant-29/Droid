import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../constants/app_constants.dart';

/// Single source of truth for the displayed app version.
/// Backed by [AppConstants.appVersion] (kept in sync with pubspec.yaml).
final appVersionProvider = Provider<String>((ref) {
  return AppConstants.appVersion;
});
