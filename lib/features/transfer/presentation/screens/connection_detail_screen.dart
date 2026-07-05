import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/ls_canvas.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../core/widgets/progress_bar.dart';
import '../providers/transfer_provider.dart';
import '../../domain/entities/transfer_session.dart';
import '../../domain/entities/session_file.dart';

class ConnectionDetailScreen extends ConsumerWidget {
  final String sessionId;

  const ConnectionDetailScreen({super.key, required this.sessionId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final sessions = ref.watch(transferProvider);
    final idx = sessions.indexWhere((s) => s.id == sessionId);
    final session = idx >= 0 ? sessions[idx] : null;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: p.textStrong),
          tooltip: 'Back',
          onPressed: () => _back(context),
        ),
        title: Text(
          'Connection',
          style: TextStyle(
            color: p.textStrong,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        actions: session == null
            ? null
            : [
                IconButton(
                  icon: Icon(Icons.copy_all_outlined, color: p.textStrong),
                  tooltip: 'Send Clipboard',
                  onPressed: () => _sendClipboard(context, ref),
                ),
              ],
      ),
      body: BackgroundCanvas(
        child: SafeArea(
          child: session == null
              ? _buildClosedState(context)
              : _buildDetail(context, session),
        ),
      ),
    );
  }

  Future<void> _sendClipboard(BuildContext context, WidgetRef ref) async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text ?? '';
      if (text.isEmpty) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Clipboard is empty')));
        return;
      }
      await ref
          .read(transferRepositoryProvider)
          .sendClipboard(sessionId: sessionId, content: text);
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Clipboard sent to peer')));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to read clipboard: $e')));
    }
  }

  void _back(BuildContext context) =>
      context.canPop() ? context.pop() : context.go('/transfer');

  Widget _buildClosedState(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.glassBgStrong,
                border: Border.all(color: p.glassStroke),
              ),
              child: Icon(Icons.link_off, color: p.textMuted, size: 28),
            ),
            const SizedBox(height: 16),
            Text(
              'Connection closed',
              style: TextStyle(
                color: p.textStrong,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'This session is no longer active.',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.textMuted, fontSize: 13.5),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => _back(context),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Back to Connections'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetail(BuildContext context, TransferSession session) {
    final p = context.palette;
    final isTransferring = session.status == 'transferring';
    final isIncoming = session.direction == 'incoming';
    final files = session.files.reversed.toList(growable: false);

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
      children: [
        _buildHeaderCard(context, session),
        if (isTransferring) ...[
          const SizedBox(height: 14),
          _buildActiveTransferCard(context, session, isIncoming),
        ],
        const SizedBox(height: 20),
        Row(
          children: [
            Text(
              'Files',
              style: TextStyle(
                color: p.textStrong,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${files.length}',
              style: TextStyle(color: p.textMuted, fontSize: 14),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (files.isEmpty)
          _buildEmptyFiles(context)
        else
          ...files.map(
            (f) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildFileRow(context, f),
            ),
          ),
      ],
    );
  }

  Widget _buildHeaderCard(BuildContext context, TransferSession session) {
    final p = context.palette;
    IconData pIcon = Icons.smartphone;
    final lower = session.peerName.toLowerCase();
    if (lower.contains('pc') ||
        lower.contains('laptop') ||
        lower.contains('windows')) {
      pIcon = Icons.laptop;
    } else if (lower.contains('mac') ||
        lower.contains('apple') ||
        lower.contains('macbook')) {
      pIcon = Icons.desktop_mac;
    }

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.glassBgStrong,
              border: Border.all(color: p.glassStroke),
            ),
            child: Icon(pIcon, color: p.azureBright, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.peerName.isNotEmpty
                      ? session.peerName
                      : 'Unknown Device',
                  style: TextStyle(
                    color: p.textStrong,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  '${session.peerIp}:${session.peerPort}',
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 12.5,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusBadge(
            status: session.status,
            pulse: session.status == 'transferring',
          ),
        ],
      ),
    );
  }

  Widget _buildActiveTransferCard(
    BuildContext context,
    TransferSession session,
    bool isIncoming,
  ) {
    final p = context.palette;
    return GlassCard(
      glow: GlassGlow.cyan,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                  ? session.batchTotalBytesTransferred / session.batchTotalSize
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
          Row(
            children: [
              Icon(Icons.swap_vert, size: 16, color: p.cyan),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  session.fileName ?? 'Transferring…',
                  style: TextStyle(color: p.textBody, fontSize: 13.5),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ProgressBar(
            value: session.progress,
            direction: isIncoming
                ? ProgressDirection.receive
                : ProgressDirection.send,
            active: true,
            showMeta: true,
            percentText: '${(session.progress * 100).toStringAsFixed(1)}%',
            leftMeta: formatSize(session.bytesTransferred),
            rightMeta: formatSize(session.fileSize),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyFiles(BuildContext context) {
    final p = context.palette;
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.folder_open_outlined, color: p.textFaint, size: 28),
            const SizedBox(height: 10),
            Text(
              'No files transferred yet',
              style: TextStyle(color: p.textMuted, fontSize: 13.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFileRow(BuildContext context, SessionFile file) {
    final p = context.palette;
    final isSent = file.direction == 'sent';
    final dirColor = isSent ? p.cyan : p.violetLight;

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.glassBgStrong,
              border: Border.all(color: p.glassStroke),
            ),
            child: Icon(
              isSent ? Icons.arrow_upward : Icons.arrow_downward,
              color: dirColor,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.fileName,
                  style: TextStyle(
                    color: p.textStrong,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  '${isSent ? 'Sent' : 'Received'} · '
                  '${formatSize(file.fileSize)} · ${_formatTime(file.timestamp)}',
                  style: TextStyle(color: p.textMuted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusBadge(status: file.status),
        ],
      ),
    );
  }

  String _formatTime(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}';
  }
}
