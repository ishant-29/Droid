import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One clipboard text received from a peer, newest first in the list.
class ClipEntry {
  final String content;
  final DateTime receivedAt;

  const ClipEntry({required this.content, required this.receivedAt});
}

/// In-memory log of clipboard texts received from peers this run. Lets the
/// user go back to an earlier clip after the system clipboard has moved on.
class ClipboardHistoryNotifier extends StateNotifier<List<ClipEntry>> {
  ClipboardHistoryNotifier() : super(const []);

  static const int maxEntries = 100;

  void add(String content) {
    if (content.trim().isEmpty) return;
    // Collapse an immediate duplicate (peers re-push on reconnect).
    if (state.isNotEmpty && state.first.content == content) return;
    var next = [
      ClipEntry(content: content, receivedAt: DateTime.now()),
      ...state,
    ];
    if (next.length > maxEntries) next = next.sublist(0, maxEntries);
    state = next;
  }

  void remove(ClipEntry entry) {
    state = state.where((e) => !identical(e, entry)).toList();
  }

  void clear() => state = const [];
}

final clipboardHistoryProvider =
    StateNotifierProvider<ClipboardHistoryNotifier, List<ClipEntry>>((ref) {
      return ClipboardHistoryNotifier();
    });
