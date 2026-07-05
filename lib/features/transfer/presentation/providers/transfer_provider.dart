import 'dart:io';
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/repositories/transfer_repository_impl.dart';
import '../../data/services/tcp_transfer_service.dart';
import '../../domain/entities/transfer_session.dart';
import '../../domain/repositories/transfer_repository.dart';
import '../../domain/services/transfer_service.dart';
import '../../../history/domain/entities/transfer_record.dart';
import '../../../history/presentation/providers/history_provider.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../../core/utils/foreground_service.dart';
import '../../../../core/utils/logger.dart';

const String _tag = 'Transfer';

final transferServiceProvider = Provider<TransferService>((ref) {
  return TcpTransferService();
});

final transferRepositoryProvider = Provider<TransferRepositoryImpl>((ref) {
  final service = ref.watch(transferServiceProvider);
  final repo = TransferRepositoryImpl(service);
  repo.onTransferComplete =
      (fileName, fileSize, peerName, peerIp, status, direction, filePath) {
        try {
          final historyNotifier = ref.read(historyProvider.notifier);
          historyNotifier.addRecord(
            TransferRecord(
              id: DateTime.now().millisecondsSinceEpoch.toString(),
              fileName: fileName,
              fileSize: fileSize,
              timestamp: DateTime.now(),
              status: status == 'completed'
                  ? 'Completed'
                  : (status == 'cancelled' ? 'Cancelled' : 'Failed'),
              direction: direction == 'outgoing' ? 'Sent' : 'Received',
              peerName: peerName,
              peerIp: peerIp,
              filePath: filePath,
            ),
          );
        } catch (e, st) {
          Logger.error(_tag, 'Failed to save transfer history', e, st);
        }
      };
  return repo;
});

class TransferNotifier extends StateNotifier<List<TransferSession>> {
  final TransferRepository _repository;
  final Ref _ref;
  StreamSubscription<List<TransferSession>>? _subscription;

  /// The files (with their folder-relative paths) last sent on a session, kept
  /// so an interrupted transfer can be retried/resumed. Keyed by session id.
  final Map<String, List<({String path, String relativePath})>> _lastBatch = {};

  TransferNotifier(this._repository, this._ref) : super([]) {
    _subscription = _repository.sessionStream.listen((sessions) {
      state = sessions;
      _updateNotification(sessions);
    });
  }

  DateTime _lastNotifUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  String _lastNotifText = '';

  /// Mirrors the active transfer into the Android foreground-service
  /// notification so progress stays visible while the app is backgrounded.
  /// Throttled to ~1/s; no-ops on other platforms inside ForegroundService.
  void _updateNotification(List<TransferSession> sessions) {
    TransferSession? active;
    for (final s in sessions) {
      if (s.status == 'transferring') active = s;
    }

    final String text;
    if (active == null) {
      text = 'Ready to receive';
    } else {
      final verb = active.direction == 'outgoing' ? 'Sending' : 'Receiving';
      final pct = (active.progress.clamp(0.0, 1.0) * 100).toStringAsFixed(0);
      final name = active.fileName ?? 'file';
      text = '$verb $name · $pct%';
    }

    final now = DateTime.now();
    if (text == _lastNotifText ||
        (active != null &&
            now.difference(_lastNotifUpdate) < const Duration(seconds: 1))) {
      return;
    }
    _lastNotifUpdate = now;
    _lastNotifText = text;
    ForegroundService.update(status: text);
  }

  /// Whether [sessionId] has a remembered batch that can be retried/resumed.
  bool canRetry(String sessionId) => _lastBatch[sessionId]?.isNotEmpty ?? false;

  Future<String> connect({
    required String peerName,
    required String peerIp,
    required int peerPort,
    String pin = '',
  }) {
    final settings = _ref.read(settingsProvider);
    return _repository.connect(
      peerName: peerName,
      peerIp: peerIp,
      peerPort: peerPort,
      pin: pin,
      deviceId: settings.deviceId,
    );
  }

  Future<void> acceptConnection(String id) async {
    await _repository.acceptConnection(id);
  }

  Future<void> rejectConnection(String id) async {
    await _repository.rejectConnection(id);
  }

  Future<void> closeConnection(String id) async {
    await _repository.closeConnection(id);
  }

  Future<void> sendFile({
    required String sessionId,
    required String filePath,
    int batchIndex = 0,
    int batchCount = 0,
    int batchTotalSize = 0,
    int batchTotalBytesTransferred = 0,
    String relativePath = '',
  }) async {
    await _repository.sendFile(
      sessionId: sessionId,
      filePath: filePath,
      batchIndex: batchIndex,
      batchCount: batchCount,
      batchTotalSize: batchTotalSize,
      batchTotalBytesTransferred: batchTotalBytesTransferred,
      relativePath: relativePath,
    );
  }

  Future<void> sendMultipleFiles({
    required String sessionId,
    required List<String> filePaths,
  }) async {
    await _sendBatch(
      sessionId: sessionId,
      entries: filePaths.map((p) => (path: p, relativePath: '')).toList(),
    );
  }

  /// Recursively sends every file under [folderPath], preserving the folder's
  /// directory structure on the receiver. The picked folder itself becomes the
  /// top-level directory on the other side (e.g. picking `Photos/` lands files
  /// under `<saveDir>/Photos/...`).
  Future<void> sendFolder({
    required String sessionId,
    required String folderPath,
  }) async {
    final dir = Directory(folderPath);
    if (!await dir.exists()) return;

    final rootName = folderPath
        .split(RegExp(r'[\\/]'))
        .where((s) => s.isNotEmpty)
        .last;
    final rootLen = folderPath.length;

    final entries = <({String path, String relativePath})>[];
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final full = entity.path;
      // Path of the file relative to the picked folder, then its parent dir.
      var rel = full.length > rootLen ? full.substring(rootLen) : full;
      rel = rel.replaceAll('\\', '/');
      while (rel.startsWith('/')) {
        rel = rel.substring(1);
      }
      final slash = rel.lastIndexOf('/');
      final relDir = slash >= 0 ? rel.substring(0, slash) : '';
      // Prefix with the picked folder's own name so it's recreated as a unit.
      final relativePath = relDir.isEmpty ? rootName : '$rootName/$relDir';
      entries.add((path: full, relativePath: relativePath));
    }

    await _sendBatch(sessionId: sessionId, entries: entries);
  }

  /// Shared sequential sender for a batch of files. Each file must finish before
  /// the next starts (the socket carries one file at a time), so this awaits
  /// every [sendFile]. Aborts the batch on the first failure/cancellation.
  /// Reconnects to the peer of a failed/interrupted [sessionId] and resends the
  /// last batch. The wire protocol resumes each file from the byte offset the
  /// receiver already has, so unchanged files transfer little or nothing.
  Future<void> retryTransfer(String sessionId) async {
    final entries = _lastBatch[sessionId];
    if (entries == null || entries.isEmpty) return;
    TransferSession? session;
    for (final s in state) {
      if (s.id == sessionId) {
        session = s;
        break;
      }
    }
    if (session == null) return;

    final newId = await connect(
      peerName: session.peerName,
      peerIp: session.peerIp,
      peerPort: session.peerPort,
    );
    _lastBatch.remove(sessionId);
    await _sendBatch(sessionId: newId, entries: entries);
  }

  Future<void> _sendBatch({
    required String sessionId,
    required List<({String path, String relativePath})> entries,
  }) async {
    // Remember the batch so it can be retried/resumed if the connection drops.
    _lastBatch[sessionId] = List.of(entries);
    int totalSize = 0;
    final files = <({String path, String relativePath, int size})>[];
    for (final e in entries) {
      try {
        final size = await File(e.path).length();
        totalSize += size;
        files.add((path: e.path, relativePath: e.relativePath, size: size));
      } catch (_) {
        // Skip missing/unreadable files.
      }
    }

    if (files.isEmpty) return;

    int sentBytes = 0;
    for (int i = 0; i < files.length; i++) {
      final item = files[i];
      try {
        await sendFile(
          sessionId: sessionId,
          filePath: item.path,
          batchIndex: i + 1,
          batchCount: files.length,
          batchTotalSize: totalSize,
          batchTotalBytesTransferred: sentBytes,
          relativePath: item.relativePath,
        );
        sentBytes += item.size;
      } catch (_) {
        break; // abort batch on error or cancellation
      }
    }
  }

  Future<void> cancelFileTransfer(String sessionId) async {
    await _repository.cancelFileTransfer(sessionId);
  }

  /// Pause an outgoing transfer; resume later via [retryTransfer], which
  /// reconnects and continues from the receiver's byte offset.
  Future<void> pauseTransfer(String sessionId) async {
    await _repository.pauseFileTransfer(sessionId);
  }

  /// Removes a kept (failed/closed) session from the list and forgets its
  /// retry batch. Used to dismiss a failed transfer the user won't retry.
  void dismissSession(String sessionId) {
    _lastBatch.remove(sessionId);
    _repository.removeSession(sessionId);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

final transferProvider =
    StateNotifierProvider<TransferNotifier, List<TransferSession>>((ref) {
      final repository = ref.watch(transferRepositoryProvider);
      return TransferNotifier(repository, ref);
    });

class PendingFilesNotifier extends StateNotifier<List<String>> {
  PendingFilesNotifier() : super(const []);

  void setFiles(List<String> paths) {
    state = List.unmodifiable(paths);
  }

  void clear() {
    state = const [];
  }
}

final pendingFilesProvider =
    StateNotifierProvider<PendingFilesNotifier, List<String>>((ref) {
      return PendingFilesNotifier();
    });
