import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/app_settings.dart';
import '../../data/settings_repository.dart';
import '../../../transfer/presentation/providers/transfer_provider.dart';
import '../../../../core/utils/logger.dart';

const String _tag = 'Settings';

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository();
});

class SettingsNotifier extends StateNotifier<AppSettings> {
  final SettingsRepository _repository;
  final Ref _ref;
  bool _loaded = false;

  SettingsNotifier(this._repository, this._ref) : super(AppSettings.initial);

  Future<void> load() async {
    if (_loaded) return;
    try {
      state = await _repository.load();
      _loaded = true;
      Logger.info(_tag, 'Settings loaded: ${state.deviceName}');
    } catch (e, st) {
      Logger.error(_tag, 'Failed to load settings', e, st);
    }
  }

  Future<void> updateDeviceName(String name) async {
    state = state.copyWith(deviceName: name);
    await _repository.save(state);
    Logger.info(_tag, 'Device name updated: $name');
  }

  Future<void> toggleDiscoverability(bool value) async {
    state = state.copyWith(isDiscoverable: value);
    await _repository.save(state);
    Logger.info(_tag, 'Discoverability: $value');
  }

  Future<void> updateSaveDirectory(String path) async {
    state = state.copyWith(saveDirectory: path);
    await _repository.save(state);
    // Apply immediately so a running receiver uses the new directory without
    // needing a rescan/restart.
    _ref.read(transferServiceProvider).saveDirectory = path;
    Logger.info(_tag, 'Save directory updated: $path');
  }

  /// User text-size preference. The value is a base body size in logical
  /// pixels; the app converts it to a global text scaler (see `app.dart`).
  Future<void> updateFontSize(double size) async {
    final clamped = size.clamp(12.0, 20.0);
    if (clamped == state.fontSize) return;
    state = state.copyWith(fontSize: clamped);
    await _repository.save(state);
    Logger.info(_tag, 'Font size updated: $clamped');
  }

  Future<void> updateConnectionPin(String pin) async {
    state = state.copyWith(connectionPin: pin);
    await _repository.save(state);
    Logger.info(_tag, 'Connection PIN updated');
  }

  Future<void> toggleClipboardSync(bool value) async {
    state = state.copyWith(clipboardSyncEnabled: value);
    await _repository.save(state);
    Logger.info(_tag, 'Clipboard sync enabled: $value');
  }

  Future<void> toggleClipboardAutoApply(bool value) async {
    state = state.copyWith(clipboardAutoApply: value);
    await _repository.save(state);
    Logger.info(_tag, 'Clipboard auto-apply enabled: $value');
  }

  Future<void> trustDevice(String id) async {
    if (state.trustedDevices.contains(id)) return;
    state = state.copyWith(trustedDevices: [...state.trustedDevices, id]);
    await _repository.save(state);
    Logger.info(_tag, 'Device trusted: $id');
  }

  /// Pin a trusted device's TLS certificate fingerprint (TOFU). Future
  /// connections to [id] presenting a different certificate are rejected.
  Future<void> pinCertificate(String id, String sha256) async {
    if (state.pinnedCertificates[id] == sha256) return;
    state = state.copyWith(
      pinnedCertificates: {...state.pinnedCertificates, id: sha256},
    );
    await _repository.save(state);
    Logger.info(_tag, 'Certificate pinned for $id');
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _repository.save(state);
    Logger.info(_tag, 'Theme mode: ${mode.name}');
  }
}

final settingsProvider = StateNotifierProvider<SettingsNotifier, AppSettings>((
  ref,
) {
  final repository = ref.watch(settingsRepositoryProvider);
  return SettingsNotifier(repository, ref);
});
