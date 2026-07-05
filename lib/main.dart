import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'features/settings/presentation/providers/settings_provider.dart';
import 'features/history/presentation/providers/history_provider.dart';
import 'features/transfer/presentation/providers/receiver_provider.dart';
import 'features/discovery/presentation/providers/discovery_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final container = ProviderContainer();
  // Settings must be loaded before the receiver reads device name / PIN /
  // save dir, so await it; history can load lazily.
  await container.read(settingsProvider.notifier).load();
  container.read(historyProvider.notifier).load();

  // Always-on receiver: bind the server + advertise from launch so the device
  // can receive while sitting on any screen. Fire-and-forget; the UI does not
  // block on the network coming up.
  unawaited(container.read(receiverProvider.notifier).start());
  unawaited(container.read(discoveryProvider.notifier).startScanning());

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const ProviderScope(child: LocalShareApp()),
    ),
  );
}
