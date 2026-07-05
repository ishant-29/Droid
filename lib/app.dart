import 'package:flutter/services.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'core/utils/logger.dart';
import 'dart:async';
import 'package:desktop_drop/desktop_drop.dart';
import 'dart:io';
import 'package:open_filex/open_filex.dart';
import 'features/settings/presentation/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/constants/app_constants.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_palette.dart';
import 'core/utils/motion.dart';
import 'core/theme/app_theme.dart';
import 'features/transfer/domain/entities/transfer_session.dart';
import 'features/transfer/presentation/providers/transfer_provider.dart';
import 'features/transfer/presentation/providers/clipboard_provider.dart';

/// How an incoming-connection popup was dismissed. Every close path (button,
/// back/Esc, or the sender cancelling out from under the dialog) funnels
/// through [_LocalShareAppState._resolve] with one of these, so the side effect
/// and the queue advance happen exactly once per request.
enum _ConnRequestOutcome { accepted, declined, dismissed }

class LocalShareApp extends ConsumerStatefulWidget {
  const LocalShareApp({super.key});

  @override
  ConsumerState<LocalShareApp> createState() => _LocalShareAppState();
}

class _LocalShareAppState extends ConsumerState<LocalShareApp> {
  /// Request ids already surfaced once, so a rebuild still carrying the same
  /// pending session never re-opens its popup. Pruned as sessions disappear.
  final Set<String> _handledIds = <String>{};

  /// Pending incoming request ids awaiting their turn — one dialog at a time.
  final List<String> _queue = <String>[];

  /// The request id whose dialog is currently on screen, or null when idle.
  String? _activeId;

  /// Context of the live dialog route, used to dismiss it programmatically.
  BuildContext? _activeDialogContext;

  /// Unique keys of files we have already shown the success banner for.
  final Set<String> _notifiedFiles = <String>{};

  StreamSubscription? _mediaSub;

  @override
  void initState() {
    super.initState();

    // Listen for media/text shared while app is in memory
    _mediaSub = ReceiveSharingIntent.instance.getMediaStream().listen(
      (value) {
        _handleSharedMedia(value);
      },
      onError: (err) {
        Logger.warning('ShareIntent', 'getMediaStream error: $err');
      },
    );

    // Get media/text shared on app launch
    ReceiveSharingIntent.instance.getInitialMedia().then((value) {
      _handleSharedMedia(value);
      ReceiveSharingIntent.instance.reset();
    });
  }

  @override
  void dispose() {
    _mediaSub?.cancel();
    super.dispose();
  }

  /// Connection statuses with a live socket — clipboard can be pushed to these.
  static const _aliveStatuses = {
    'accepted',
    'transferring',
    'completed',
    'failed',
    'cancelled',
  };

  void _handleSharedMedia(List<SharedMediaFile> files) async {
    if (files.isEmpty) return;

    // Shared text/URLs go to the peer's CLIPBOARD (not as a file) — this is the
    // background-friendly way to push text from the phone: select text → Share
    // → LocalShare, no foreground clipboard polling needed.
    final sharedText = files
        .where(
          (f) =>
              f.type == SharedMediaType.text || f.type == SharedMediaType.url,
        )
        .map((f) => f.path)
        .where((t) => t.trim().isNotEmpty)
        .join('\n');

    final List<String> paths = [
      for (final f in files)
        if (f.type != SharedMediaType.text && f.type != SharedMediaType.url)
          f.path,
    ];

    if (sharedText.isNotEmpty) {
      final sessions = ref
          .read(transferProvider)
          .where((s) => _aliveStatuses.contains(s.status))
          .toList();

      if (sessions.isNotEmpty) {
        final repo = ref.read(transferRepositoryProvider);
        for (final s in sessions) {
          repo.sendClipboard(sessionId: s.id, content: sharedText);
        }
        Logger.info(
          'ShareIntent',
          'Shared text pushed to clipboard of ${sessions.length} peer(s)',
        );
        _showShareToast('Text sent to ${sessions.length} device(s)');
      } else {
        // No live connection — let the user connect, then send as a text file
        // so the content isn't lost.
        try {
          final file = File(
            '${Directory.systemTemp.path}/shared_${DateTime.now().millisecondsSinceEpoch}.txt',
          );
          await file.writeAsString(sharedText);
          paths.add(file.path);
        } catch (e, st) {
          Logger.error(
            'ShareIntent',
            'Failed to write shared text to temp file',
            e,
            st,
          );
        }
        _showShareToast('Connect to a device to send the text');
      }
    }

    if (paths.isNotEmpty) {
      // Prefer an already-connected peer: push the files down the live socket
      // instead of routing through /devices, which would dial a brand-new
      // connection and make the other side re-approve. Only idle sessions are
      // eligible — sendFile throws if a transfer is already in flight.
      const idleLive = {'accepted', 'completed'};
      TransferSession? target;
      for (final s in ref.read(transferProvider)) {
        if (idleLive.contains(s.status)) target = s; // last = most recent
      }
      if (target != null) {
        unawaited(
          ref
              .read(transferProvider.notifier)
              .sendMultipleFiles(sessionId: target.id, filePaths: paths),
        );
        AppRouter.router.go('/transfer');
        _showShareToast(
          'Sending to ${target.peerName.isNotEmpty ? target.peerName : 'connected device'}',
        );
      } else {
        ref.read(pendingFilesProvider.notifier).setFiles(paths);
        AppRouter.router.go('/devices');
      }
    }
  }

  void _showShareToast(String message) {
    final ctx = AppRouter.rootNavigatorKey.currentContext;
    if (ctx == null) return;
    final p = ctx.palette;
    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        backgroundColor: p.canvasRaised,
        behavior: SnackBarBehavior.floating,
        content: Text(message, style: TextStyle(color: p.textStrong)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Bootstrap the universal clipboard sync controller so it runs globally
    ref.watch(clipboardSyncControllerProvider);

    // Global text-size preference (accessibility). The stored value is a base
    // body size in logical px; 14 is the design baseline. Clamp the resulting
    // scale so layouts never break at the extremes.
    final fontSize = ref.watch(settingsProvider.select((s) => s.fontSize));
    final textScale = (fontSize / 14.0).clamp(0.9, 1.35);

    // Surface incoming connection requests as a modal popup over any screen.
    ref.listen<List<TransferSession>>(transferProvider, (_, next) {
      _syncRequests(next);
      _syncCompletedFiles(next);
    });

    return DropTarget(
      onDragDone: (details) {
        final paths = details.files.map((f) => f.path).toList();
        if (paths.isNotEmpty) {
          ref.read(pendingFilesProvider.notifier).setFiles(paths);
          AppRouter.router.go('/devices');
        }
      },
      child: MaterialApp.router(
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ref.watch(settingsProvider.select((s) => s.themeMode)),
        routerConfig: AppRouter.router,
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(
              textScaler: TextScaler.linear(textScale.toDouble()),
            ),
            child: child ?? const SizedBox.shrink(),
          );
        },
      ),
    );
  }

  void _syncRequests(List<TransferSession> sessions) {
    // Auto-dismiss the live dialog if its request left 'pending' (sender
    // cancelled / timed out) or the session disappeared entirely.
    final activeId = _activeId;
    if (activeId != null) {
      final match = sessions.where((s) => s.id == activeId);
      if (match.isEmpty || match.first.status != 'pending') {
        _resolve(_ConnRequestOutcome.dismissed);
      }
    }

    // Drop queued requests that are no longer pending incoming.
    _queue.removeWhere((id) {
      final match = sessions.where((s) => s.id == id);
      return match.isEmpty || match.first.status != 'pending';
    });

    final settings = ref.read(settingsProvider);
    final trusted = settings.trustedDevices;

    // Enqueue freshly-arrived pending incoming requests, once each.
    for (final s in sessions) {
      if (s.direction == 'incoming' &&
          s.status == 'pending' &&
          !_handledIds.contains(s.id)) {
        _handledIds.add(s.id);
        if (s.peerId.isNotEmpty && trusted.contains(s.peerId)) {
          // Auto-accept trusted devices!
          ref.read(transferProvider.notifier).acceptConnection(s.id);
          AppRouter.rootNavigatorKey.currentContext?.go('/transfer');
        } else {
          _queue.add(s.id);
        }
      }
    }

    // Forget ids whose session is gone so the set can't grow without bound.
    _handledIds.removeWhere((id) => !sessions.any((s) => s.id == id));

    _showNext();
  }

  void _showNext() {
    if (_activeId != null || _queue.isEmpty) return;

    final sessions = ref.read(transferProvider);
    while (_queue.isNotEmpty) {
      final id = _queue.removeAt(0);
      final match = sessions.where((s) => s.id == id);
      if (match.isEmpty || match.first.status != 'pending') continue;
      _showDialogFor(match.first);
      return;
    }
  }

  void _showDialogFor(TransferSession session) {
    final navContext = AppRouter.rootNavigatorKey.currentContext;
    if (navContext == null) {
      // Navigator not mounted yet — requeue and retry on the next frame.
      _queue.insert(0, session.id);
      WidgetsBinding.instance.addPostFrameCallback((_) => _showNext());
      return;
    }

    _activeId = session.id;
    showGeneralDialog<void>(
      context: navContext,
      barrierDismissible: false,
      barrierLabel: 'Incoming connection',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 280),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        if (Motion.reduced(context)) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: curved.drive(Tween(begin: 0.9, end: 1.0)),
            child: child,
          ),
        );
      },
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        _activeDialogContext = dialogContext;
        return PopScope(
          // We own every dismissal: with canPop false the framework reports
          // back / Esc here instead of silently popping, and we treat it as
          // Decline.
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _resolve(_ConnRequestOutcome.declined);
          },
          child: _IncomingRequestDialog(
            session: session,
            onDecline: () => _resolve(_ConnRequestOutcome.declined),
            onConnect: (trust) =>
                _resolve(_ConnRequestOutcome.accepted, trust: trust),
          ),
        );
      },
    );
  }

  void _resolve(_ConnRequestOutcome outcome, {bool trust = false}) {
    final id = _activeId;
    if (id == null) return; // already resolved — ignore re-entrant calls
    _activeId = null; // clear synchronously so this runs once per request

    final dialogContext = _activeDialogContext;
    _activeDialogContext = null;
    if (dialogContext != null && dialogContext.mounted) {
      Navigator.of(dialogContext).pop();
    }

    final notifier = ref.read(transferProvider.notifier);
    switch (outcome) {
      case _ConnRequestOutcome.accepted:
        if (trust) {
          final sessions = ref.read(transferProvider);
          final idx = sessions.indexWhere((s) => s.id == id);
          if (idx >= 0) {
            final peerId = sessions[idx].peerId;
            if (peerId.isNotEmpty) {
              ref.read(settingsProvider.notifier).trustDevice(peerId);
            }
          }
        }
        notifier.acceptConnection(id);
        AppRouter.rootNavigatorKey.currentContext?.go('/transfer');
        break;
      case _ConnRequestOutcome.declined:
        notifier.rejectConnection(id);
        break;
      case _ConnRequestOutcome.dismissed:
        break;
    }

    _showNext();
  }

  void _syncCompletedFiles(List<TransferSession> sessions) {
    final saveDir = ref.read(settingsProvider).saveDirectory;

    for (final s in sessions) {
      for (final f in s.files) {
        if (f.direction == 'received' && f.status == 'completed') {
          final key = '${s.id}|${f.fileName}|${f.fileSize}';
          if (!_notifiedFiles.contains(key)) {
            _notifiedFiles.add(key);
            SystemSound.play(SystemSoundType.click);
            _showSuccessBanner(f.fileName, saveDir);
          }
        }
      }
    }

    // Clean up _notifiedFiles for sessions that are gone.
    _notifiedFiles.removeWhere((key) {
      final sid = key.split('|').first;
      return !sessions.any((s) => s.id == sid);
    });
  }

  void _showSuccessBanner(String fileName, String saveDir) {
    final navContext = AppRouter.rootNavigatorKey.currentContext;
    if (navContext == null) return;
    final p = navContext.palette;

    final filePath = '$saveDir/$fileName';

    ScaffoldMessenger.of(navContext).showSnackBar(
      SnackBar(
        backgroundColor: p.canvasRaised,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.glassStroke),
        ),
        duration: const Duration(seconds: 5),
        content: Row(
          children: [
            Icon(Icons.check_circle, color: p.success, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Received $fileName',
                style: TextStyle(color: p.textStrong, fontSize: 13.5),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton(
              onPressed: () async {
                try {
                  ScaffoldMessenger.of(navContext).hideCurrentSnackBar();
                  await OpenFilex.open(filePath);
                } catch (_) {}
              },
              child: Text(
                'OPEN',
                style: TextStyle(color: p.cyan, fontWeight: FontWeight.bold),
              ),
            ),
            TextButton(
              onPressed: () async {
                try {
                  ScaffoldMessenger.of(navContext).hideCurrentSnackBar();
                  if (Platform.isWindows) {
                    await Process.run('explorer.exe', ['/select,', filePath]);
                  } else {
                    await OpenFilex.open(saveDir);
                  }
                } catch (_) {}
              },
              child: Text(
                'FOLDER',
                style: TextStyle(
                  color: p.textMuted,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IncomingRequestDialog extends StatefulWidget {
  const _IncomingRequestDialog({
    required this.session,
    required this.onDecline,
    required this.onConnect,
  });

  final TransferSession session;
  final VoidCallback onDecline;
  final void Function(bool trust) onConnect;

  @override
  State<_IncomingRequestDialog> createState() => _IncomingRequestDialogState();
}

class _IncomingRequestDialogState extends State<_IncomingRequestDialog> {
  bool _trust = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final session = widget.session;
    final name = session.peerName.isNotEmpty
        ? session.peerName
        : 'Unknown Device';

    return AlertDialog(
      backgroundColor: p.canvasRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.glassStroke),
      ),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      title: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.glassTintAzure,
              border: Border.all(color: p.glassStroke),
            ),
            child: Icon(Icons.wifi_tethering, color: p.azureBright, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Incoming Connection',
              style: TextStyle(
                color: p.textStrong,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: p.glassBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.glassStroke),
            ),
            child: Row(
              children: [
                Icon(Icons.smartphone, size: 18, color: p.textMuted),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: TextStyle(
                          color: p.textStrong,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${session.peerIp}:${session.peerPort}',
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 12,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '$name wants to connect.',
            style: TextStyle(color: p.textBody, fontSize: 14, height: 1.35),
          ),
          if (session.peerId.isNotEmpty) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: Checkbox(
                    value: _trust,
                    onChanged: (val) => setState(() => _trust = val ?? false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Always accept from this device',
                    style: TextStyle(color: p.textStrong, fontSize: 13.5),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      actions: [
        OutlinedButton.icon(
          onPressed: widget.onDecline,
          icon: const Icon(Icons.close, size: 16),
          label: const Text('Decline'),
        ),
        ElevatedButton.icon(
          onPressed: () => widget.onConnect(_trust),
          icon: const Icon(Icons.check, size: 16),
          label: const Text('Connect'),
        ),
      ],
    );
  }
}
