import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/utils/motion.dart';
import '../../../../core/utils/share_actions.dart';
import '../../../../core/widgets/ls_scaffold.dart';
import '../../../../core/widgets/file_thumbnail.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/status_badge.dart';
import '../providers/history_provider.dart';
import '../../domain/entities/transfer_record.dart';

String _formatTime(DateTime dt) {
  final now = DateTime.now();
  final difference = now.difference(dt);
  if (difference.inMinutes < 1) return 'Just now';
  if (difference.inMinutes < 60) return '${difference.inMinutes}m ago';
  if (difference.inHours < 24) return '${difference.inHours}h ago';
  return '${dt.day}/${dt.month} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  String _activeFilter = 'All';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final records = ref.watch(historyProvider);

    final filteredRecords = records.where((r) {
      if (_activeFilter == 'All') return true;
      if (_activeFilter == 'Sent') return r.direction == 'Sent';
      if (_activeFilter == 'Received') return r.direction == 'Received';
      return true;
    }).toList();

    return LsScaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'History',
          style: TextStyle(
            color: p.textStrong,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.delete_sweep_outlined, color: p.textStrong),
            tooltip: 'Clear History',
            onPressed: () => ref.read(historyProvider.notifier).clearHistory(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(
          children: [
            const SizedBox(height: 12),
            _buildSegmentedTabs(context, p),
            const SizedBox(height: 16),
            Expanded(
              child: filteredRecords.isEmpty
                  ? _buildEmptyState(context, p)
                  : ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: filteredRecords.length,
                      itemBuilder: (context, index) {
                        final record = filteredRecords[index];
                        return Entrance(
                          key: ValueKey(record.id),
                          index: index,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: _buildHistoryTile(context, p, record),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentedTabs(BuildContext context, AppPalette p) {
    final tabs = ['All', 'Sent', 'Received'];
    return Container(
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.glassBg,
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: p.glassStroke),
      ),
      child: Row(
        children: List.generate(tabs.length, (index) {
          final tab = tabs[index];
          final isSelected = _activeFilter == tab;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _activeFilter = tab),
              child: Container(
                decoration: BoxDecoration(
                  color: isSelected ? p.glassBgStrong : Colors.transparent,
                  borderRadius: BorderRadius.circular(9999),
                  border: isSelected
                      ? Border.all(color: p.glassStroke, width: 1)
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  tab,
                  style: TextStyle(
                    color: isSelected ? p.textStrong : p.textMuted,
                    fontSize: 13,
                    fontWeight: isSelected
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, AppPalette p) {
    final filtered = _activeFilter != 'All';
    return Center(
      child: GlassCard(
        padding: const EdgeInsets.all(26),
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: p.glassBgStrong,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: p.glassStroke),
              ),
              child: Icon(Icons.history_rounded, size: 24, color: p.textFaint),
            ),
            const SizedBox(height: 14),
            Text(
              filtered
                  ? 'No ${_activeFilter.toLowerCase()} transfers'
                  : 'No transfers yet',
              style: TextStyle(
                color: p.textStrong,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              filtered
                  ? 'Try a different filter, or send something new.'
                  : 'Files you send and receive will show up here.',
              style: TextStyle(color: p.textMuted, fontSize: 13, height: 1.35),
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
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryTile(
    BuildContext context,
    AppPalette p,
    TransferRecord record,
  ) {
    final isSent = record.direction == 'Sent';
    final dateStr = _formatTime(record.timestamp);

    return GlassCard(
      interactive: true,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          // Image files show a real thumbnail; other types get a type icon
          // with a small direction badge in the corner.
          Stack(
            clipBehavior: Clip.none,
            children: [
              FileThumbnail(
                fileName: record.fileName,
                filePath: record.filePath,
                size: 42,
                fallbackColor: isSent ? p.cyan : p.violetLight,
              ),
              Positioned(
                right: -3,
                bottom: -3,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: isSent ? p.glassTintCyan : p.violetSoft,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.glassStroke),
                  ),
                  child: Icon(
                    isSent ? Icons.arrow_upward : Icons.arrow_downward,
                    color: isSent ? p.cyan : p.violetLight,
                    size: 11,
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
                Text(
                  record.fileName,
                  style: TextStyle(
                    color: p.textStrong,
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${record.peerName} · $dateStr',
                  style: TextStyle(color: p.textMuted, fontSize: 11.5),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                formatSize(record.fileSize),
                style: TextStyle(
                  color: p.textStrong,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 6),
              StatusBadge(status: record.status.toLowerCase()),
            ],
          ),
        ],
      ),
    );
  }
}
