import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_palette.dart';
import '../../features/transfer/presentation/providers/transfer_provider.dart';

class ShareActions {
  const ShareActions._();

  static Future<void> pickFilesToSend(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final result = await FilePicker.platform.pickFiles(allowMultiple: true);
    final paths = result?.paths.whereType<String>().toList() ?? const [];
    if (paths.isEmpty) return;
    if (!context.mounted) return;

    ref.read(pendingFilesProvider.notifier).setFiles(paths);
    context.go('/devices');
    _toast(
      context,
      '${paths.length} file${paths.length == 1 ? '' : 's'} ready — pick a device',
    );
  }

  static void _toast(BuildContext context, String message) {
    final p = context.palette;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.canvasRaised,
        content: Text(
          message,
          style: TextStyle(color: p.textStrong, fontSize: 13.5),
        ),
      ),
    );
  }
}
