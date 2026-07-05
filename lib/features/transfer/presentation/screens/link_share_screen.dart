import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_palette.dart';
import '../../../../core/utils/motion.dart';
import '../../../../core/widgets/file_thumbnail.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/ls_scaffold.dart';
import '../providers/link_share_provider.dart';

/// "Share via link": serve picked files over plain HTTP so any browser on the
/// same WiFi can download them — no app needed on the receiving device.
class LinkShareScreen extends ConsumerWidget {
  const LinkShareScreen({super.key});

  Future<void> _pickAndStart(WidgetRef ref) async {
    final result = await FilePicker.platform.pickFiles(allowMultiple: true);
    final paths = result?.paths.whereType<String>().toList() ?? const [];
    if (paths.isEmpty) return;
    await ref.read(linkShareProvider.notifier).start(paths);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final share = ref.watch(linkShareProvider);

    return LsScaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: p.textStrong),
          onPressed: () => context.go('/'),
        ),
        title: Text(
          'Share via Link',
          style: TextStyle(
            color: p.textStrong,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Entrance(
              child: GlassCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.language, color: p.cyan, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'No app on the other device?',
                            style: TextStyle(
                              color: p.textStrong,
                              fontWeight: FontWeight.bold,
                              fontSize: 15.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Pick files, then open the link below in any browser on '
                      'the same WiFi — phone, laptop, TV. Transfers stay on '
                      'your local network.',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            if (!share.running)
              Entrance(
                index: 1,
                child: Container(
                  height: 52,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: LinearGradient(colors: [p.azureBright, p.cyan]),
                  ),
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: p.textOnAccent,
                    ),
                    onPressed: () => _pickAndStart(ref),
                    icon: const Icon(Icons.add_link, size: 20),
                    label: const Text(
                      'Pick files & start sharing',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              )
            else ...[
              Entrance(
                index: 1,
                child: GlassCard(
                  glow: GlassGlow.cyan,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'OPEN THIS IN A BROWSER',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                          color: p.textMuted,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (share.url.isEmpty)
                        Text(
                          'No WiFi address found — connect this device to '
                          'your WiFi network and try again.',
                          style: TextStyle(color: p.error, fontSize: 13.5),
                        )
                      else
                        Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                share.url,
                                style: TextStyle(
                                  color: p.cyan,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Copy link',
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: share.url),
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      behavior: SnackBarBehavior.floating,
                                      backgroundColor: p.canvasRaised,
                                      content: Text(
                                        'Link copied',
                                        style: TextStyle(color: p.textStrong),
                                      ),
                                    ),
                                  );
                                }
                              },
                              icon: Icon(Icons.copy, color: p.textStrong),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Entrance(
                index: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SHARING ${share.files.length} FILE${share.files.length == 1 ? '' : 'S'}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: p.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final path in share.files)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: p.glassBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: p.glassStroke),
                        ),
                        child: Row(
                          children: [
                            FileThumbnail(
                              fileName: path.split(RegExp(r'[\\/]')).last,
                              filePath: path,
                              size: 30,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                path.split(RegExp(r'[\\/]')).last,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textBody,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Entrance(
                index: 3,
                child: OutlinedButton.icon(
                  onPressed: () => ref.read(linkShareProvider.notifier).stop(),
                  icon: Icon(
                    Icons.stop_circle_outlined,
                    size: 18,
                    color: p.error,
                  ),
                  label: Text('Stop sharing', style: TextStyle(color: p.error)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: BorderSide(color: p.error.withValues(alpha: 0.3)),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
