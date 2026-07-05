import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/utils/motion.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/ls_scaffold.dart';
import '../providers/clipboard_history_provider.dart';

String _clipTime(DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  return '${dt.day}/${dt.month} '
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}

/// Received-clipboard log: every text a peer pushed this run, newest first,
/// with one-tap copy back onto the local clipboard.
class ClipboardHistoryScreen extends ConsumerWidget {
  const ClipboardHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final clips = ref.watch(clipboardHistoryProvider);

    return LsScaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: p.textStrong),
          onPressed: () => context.go('/'),
        ),
        title: Text(
          'Clipboard History',
          style: TextStyle(
            color: p.textStrong,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        actions: [
          if (clips.isNotEmpty)
            IconButton(
              icon: Icon(Icons.delete_sweep_outlined, color: p.textStrong),
              tooltip: 'Clear all',
              onPressed: () =>
                  ref.read(clipboardHistoryProvider.notifier).clear(),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: clips.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.content_paste_off_outlined,
                    size: 44,
                    color: p.textFaint,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No clips received yet',
                    style: TextStyle(
                      color: p.textStrong,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: Text(
                      'Text a connected device shares or syncs will show up '
                      'here so you can copy it again later.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.textMuted, fontSize: 13),
                    ),
                  ),
                ],
              ),
            )
          : ListView.builder(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
              itemCount: clips.length,
              itemBuilder: (context, index) {
                final clip = clips[index];
                return Entrance(
                  key: ObjectKey(clip),
                  index: index,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: GlassCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            clip.content,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textBody,
                              fontSize: 13.5,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Text(
                                _clipTime(clip.receivedAt),
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 11.5,
                                  fontFamily: 'monospace',
                                ),
                              ),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: () => ref
                                    .read(clipboardHistoryProvider.notifier)
                                    .remove(clip),
                                icon: Icon(
                                  Icons.delete_outline,
                                  size: 15,
                                  color: p.textMuted,
                                ),
                                label: Text(
                                  'Remove',
                                  style: TextStyle(
                                    color: p.textMuted,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: clip.content),
                                  );
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        behavior: SnackBarBehavior.floating,
                                        backgroundColor: p.canvasRaised,
                                        content: Text(
                                          'Copied to clipboard',
                                          style: TextStyle(color: p.textStrong),
                                        ),
                                      ),
                                    );
                                  }
                                },
                                icon: Icon(Icons.copy, size: 15, color: p.cyan),
                                label: Text(
                                  'Copy',
                                  style: TextStyle(
                                    color: p.cyan,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
