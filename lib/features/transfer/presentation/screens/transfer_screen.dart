import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/utils/motion.dart';
import '../../../../core/utils/share_actions.dart';
import '../../../../core/widgets/ls_scaffold.dart';
import '../../../../core/widgets/file_thumbnail.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../core/widgets/progress_bar.dart';
import '../providers/transfer_provider.dart';
import '../../domain/entities/transfer_session.dart';
import '../../domain/entities/session_file.dart';
import '../../../discovery/domain/entities/device.dart';
import '../../../settings/presentation/providers/settings_provider.dart';

String _formatSpeed(double speed) {
  if (speed < 1024) return '${speed.toStringAsFixed(0)} B/s';
  if (speed < 1024 * 1024) return '${(speed / 1024).toStringAsFixed(1)} KB/s';
  return '${(speed / (1024 * 1024)).toStringAsFixed(1)} MB/s';
}

String _formatEta(int seconds) {
  if (seconds <= 0) return '0s remaining';
  if (seconds < 60) return '${seconds}s remaining';
  if (seconds < 3600) return '${seconds ~/ 60}m ${seconds % 60}s remaining';
  return '${seconds ~/ 3600}h ${(seconds % 3600) ~/ 60}m remaining';
}

class TransferScreen extends ConsumerStatefulWidget {
  final Device? device;
  final List<String>? pendingFiles;

  const TransferScreen({super.key, this.device, this.pendingFiles});

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  @override
  void initState() {
    super.initState();
    final device = widget.device;
    if (device != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _connectToPeer(device);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sessions = ref.watch(transferProvider);

    return LsScaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Connections',
          style: TextStyle(
            color: p.textStrong,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: sessions.isEmpty
          ? _buildEmptyState(context)
          : ListView.builder(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              itemCount: sessions.length,
              itemBuilder: (context, index) {
                final session = sessions[index];
                return Entrance(
                  key: ValueKey(session.id),
                  index: index,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    child: _buildSessionCard(context, ref, session),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _connectToPeer(Device device) async {
    try {
      // Reuse a live idle session to this peer (either direction — the wire
      // protocol is symmetric) rather than dialing again, which would pop the
      // approval dialog on the other side a second time.
      String? sessionId;
      for (final s in ref.read(transferProvider)) {
        if (s.peerIp == device.ip &&
            (s.status == 'accepted' || s.status == 'completed')) {
          sessionId = s.id; // last match = most recent
        }
      }

      if (sessionId == null) {
        final pin = ref.read(settingsProvider).connectionPin;
        sessionId = await ref
            .read(transferProvider.notifier)
            .connect(
              peerName: device.name,
              peerIp: device.ip,
              peerPort: device.port,
              pin: pin,
            );
      }
      final files = widget.pendingFiles;
      if (files != null && files.isNotEmpty && mounted) {
        await ref
            .read(transferProvider.notifier)
            .sendMultipleFiles(sessionId: sessionId, filePaths: files);
      }
    } catch (e) {
      if (!mounted) return;
      final p = context.palette;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: p.error,
          content: Text(
            'Connection failed: $e',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    }
  }

  Future<void> _pickAndSend(String sessionId) async {
    final result = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (result == null) return;
    final paths = result.paths.whereType<String>().toList();
    if (paths.isEmpty) return;
    await ref
        .read(transferProvider.notifier)
        .sendMultipleFiles(sessionId: sessionId, filePaths: paths);
  }

  Future<void> _pickAndSendFolder(String sessionId) async {
    final dirPath = await FilePicker.platform.getDirectoryPath();
    if (dirPath == null) return;
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Scanning folder…')));
    await ref
        .read(transferProvider.notifier)
        .sendFolder(sessionId: sessionId, folderPath: dirPath);
  }

  Widget _buildEmptyState(BuildContext context) {
    final p = context.palette;
    return Center(
      child: GlassCard(
        padding: const EdgeInsets.all(28),
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: p.glassBgStrong,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: p.glassStroke),
              ),
              child: Icon(
                Icons.swap_vert_rounded,
                size: 26,
                color: p.textFaint,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'No active connections',
              style: TextStyle(
                color: p.textStrong,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Pick files to send, or find a device to connect to.',
              style: TextStyle(
                color: p.textMuted,
                fontSize: 13.5,
                height: 1.35,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => ShareActions.pickFilesToSend(context, ref),
                icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                label: const Text('Send files'),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => context.go('/devices'),
                icon: const Icon(Icons.radar, size: 18),
                label: const Text('Find devices'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSessionFileRow(BuildContext context, SessionFile file) {
    final p = context.palette;
    final isSent = file.direction == 'sent';
    final dirColor = isSent ? p.cyan : p.violet;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.glassBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.glassStroke),
      ),
      child: Row(
        children: [
          FileThumbnail(
            fileName: file.fileName,
            filePath: file.filePath,
            size: 30,
            fallbackColor: dirColor,
          ),
          const SizedBox(width: 8),
          Icon(
            isSent ? Icons.arrow_upward : Icons.arrow_downward,
            size: 16,
            color: dirColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              file.fileName,
              style: TextStyle(color: p.textBody, fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatSize(file.fileSize),
            style: TextStyle(
              color: p.textMuted,
              fontSize: 12,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionCard(
    BuildContext context,
    WidgetRef ref,
    TransferSession session,
  ) {
    final p = context.palette;
    final isIncoming = session.direction == 'incoming';
    final isTransferring = session.status == 'transferring';
    final isCompleted = session.status == 'completed';
    final isFailed = session.status == 'failed';
    final isCancelled = session.status == 'cancelled';
    final isAccepted = session.status == 'accepted';
    final isPending = session.status == 'pending';
    final isRejected = session.status == 'rejected';
    final isPaused = session.status == 'paused';
    final isAlive = isAccepted || isCompleted || isFailed || isCancelled;
    final canRetry =
        (isFailed || isPaused) &&
        !isIncoming &&
        ref.read(transferProvider.notifier).canRetry(session.id);

    IconData pIcon = Icons.smartphone;
    final pLower = session.peerName.toLowerCase();
    if (pLower.contains('pc') ||
        pLower.contains('laptop') ||
        pLower.contains('windows')) {
      pIcon = Icons.laptop;
    } else if (pLower.contains('mac') ||
        pLower.contains('apple') ||
        pLower.contains('macbook')) {
      pIcon = Icons.desktop_mac;
    }

    GlassGlow glow = GlassGlow.none;
    if (isTransferring) {
      glow = GlassGlow.cyan;
    } else if (isCompleted) {
      glow = GlassGlow.ok;
    } else if (isPending || isAccepted) {
      glow = GlassGlow.azure;
    }

    return GlassCard(
      glow: glow,
      interactive: true,
      onTap: () => context.push('/connection/${session.id}'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Stack(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.glassBgStrong,
                      border: Border.all(color: p.glassStroke),
                    ),
                    child: Icon(pIcon, color: p.azureBright, size: 20),
                  ),
                  if (isAccepted || isTransferring)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.success,
                          border: Border.all(color: p.canvasRaised, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          isIncoming
                              ? Icons.arrow_downward
                              : Icons.arrow_upward,
                          size: 14,
                          color: isIncoming ? p.violet : p.cyan,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            session.peerName.isNotEmpty
                                ? session.peerName
                                : 'Unknown Device',
                            style: TextStyle(
                              color: p.textStrong,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${session.peerIp}:${session.peerPort}',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 11.5,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(status: session.status, pulse: isTransferring),
            ],
          ),

          if (session.files.isNotEmpty)
            Padding(
              key: const ValueKey('file-stack'),
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                children: [
                  for (final f in session.files.reversed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _buildSessionFileRow(context, f),
                    ),
                ],
              ),
            ),

          if (isTransferring)
            Padding(
              key: const ValueKey('progress'),
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (session.fileName != null) ...[
                    Row(
                      children: [
                        Icon(
                          isIncoming
                              ? Icons.arrow_downward
                              : Icons.arrow_upward,
                          size: 14,
                          color: isIncoming ? p.violet : p.cyan,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            session.fileName!,
                            style: TextStyle(color: p.textBody, fontSize: 13),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (session.batchTotalCount > 1) ...[
                    Text(
                      'Overall Progress',
                      style: TextStyle(
                        color: p.textStrong,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ProgressBar(
                      value: session.batchTotalSize > 0
                          ? session.batchTotalBytesTransferred /
                                session.batchTotalSize
                          : 0.0,
                      direction: isIncoming
                          ? ProgressDirection.receive
                          : ProgressDirection.send,
                      active: true,
                      showMeta: true,
                      percentText:
                          '${((session.batchTotalSize > 0 ? session.batchTotalBytesTransferred / session.batchTotalSize : 0.0) * 100).toStringAsFixed(1)}%',
                      leftMeta:
                          'File ${session.batchCurrentIndex} of ${session.batchTotalCount}',
                      rightMeta:
                          '${formatSize(session.batchTotalBytesTransferred)} / ${formatSize(session.batchTotalSize)}',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Current File',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  ProgressBar(
                    value: session.progress,
                    direction: isIncoming
                        ? ProgressDirection.receive
                        : ProgressDirection.send,
                    active: true,
                    showMeta: true,
                    percentText:
                        '${(session.progress * 100).toStringAsFixed(1)}%',
                    leftMeta: formatSize(session.bytesTransferred),
                    rightMeta:
                        '${_formatSpeed(session.speed)} · ${_formatEta(session.etaSeconds)}',
                  ),
                ],
              ),
            ),

          if (isPending || isAlive || isTransferring || isRejected || isPaused)
            Padding(
              key: const ValueKey('actions'),
              padding: const EdgeInsets.only(top: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (isPending && isIncoming) ...[
                    OutlinedButton.icon(
                      onPressed: () => ref
                          .read(transferProvider.notifier)
                          .rejectConnection(session.id),
                      icon: const Icon(Icons.close, size: 16),
                      label: const Text('Reject'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: () => ref
                          .read(transferProvider.notifier)
                          .acceptConnection(session.id),
                      icon: const Icon(Icons.check, size: 16),
                      label: const Text('Accept'),
                    ),
                  ] else if (isTransferring) ...[
                    if (!isIncoming) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => ref
                              .read(transferProvider.notifier)
                              .pauseTransfer(session.id),
                          icon: Icon(Icons.pause, size: 16, color: p.warning),
                          label: Text(
                            'Pause',
                            style: TextStyle(color: p.warning),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: p.warning.withValues(alpha: 0.3),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => ref
                            .read(transferProvider.notifier)
                            .cancelFileTransfer(session.id),
                        icon: Icon(Icons.close, size: 16, color: p.error),
                        label: Text(
                          'Cancel Transfer',
                          style: TextStyle(color: p.error),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                            color: p.error.withValues(alpha: 0.3),
                          ),
                        ),
                      ),
                    ),
                  ] else if (canRetry) ...[
                    OutlinedButton.icon(
                      onPressed: () => ref
                          .read(transferProvider.notifier)
                          .dismissSession(session.id),
                      icon: Icon(Icons.close, size: 16, color: p.error),
                      label: Text('Dismiss', style: TextStyle(color: p.error)),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: p.error.withValues(alpha: 0.3)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: () => ref
                          .read(transferProvider.notifier)
                          .retryTransfer(session.id),
                      icon: Icon(
                        isPaused ? Icons.play_arrow : Icons.refresh,
                        size: 16,
                      ),
                      label: Text(isPaused ? 'Resume' : 'Retry'),
                    ),
                  ] else if (isAlive) ...[
                    Flexible(
                      child: OutlinedButton.icon(
                        onPressed: () => ref
                            .read(transferProvider.notifier)
                            .closeConnection(session.id),
                        icon: Icon(Icons.link_off, size: 16, color: p.error),
                        label: Text(
                          'Disconnect',
                          style: TextStyle(color: p.error),
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                            color: p.error.withValues(alpha: 0.3),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () => _pickAndSendFolder(session.id),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      child: const Icon(Icons.drive_folder_upload, size: 18),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: ElevatedButton.icon(
                        onPressed: () => _pickAndSend(session.id),
                        icon: const Icon(Icons.upload, size: 16),
                        label: Text(
                          isCompleted ? 'Send Another' : 'Send File',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ] else if (isRejected)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => ref
                            .read(transferProvider.notifier)
                            .closeConnection(session.id),
                        icon: const Icon(Icons.close, size: 16),
                        label: const Text('Close'),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
