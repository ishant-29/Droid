import 'dart:async';
import '../../domain/entities/transfer_session.dart';
import '../../domain/entities/session_file.dart';
import '../../domain/repositories/transfer_repository.dart';
import '../../domain/services/transfer_service.dart';

typedef TransferCompleteCallback =
    void Function(
      String fileName,
      double fileSize,
      String peerName,
      String peerIp,
      String status,
      String direction,
      String filePath,
    );

class TransferRepositoryImpl implements TransferRepository {
  final TransferService _service;
  final List<TransferSession> _sessions = [];

  /// Last logged terminal-file key per session id, used to collapse duplicate
  /// terminal progress events so one finished file yields exactly one entry.
  final Map<String, String> _loggedTerminalKey = {};
  StreamController<List<TransferSession>>? _controller;
  StreamSubscription<ConnectionEvent>? _connectionSub;
  StreamSubscription<FileTransferProgress>? _fileSub;
  TransferCompleteCallback? onTransferComplete;

  TransferRepositoryImpl(this._service) {
    _connectionSub = _service.connectionEvents.listen(_onConnectionEvent);
    _fileSub = _service.fileProgress.listen(_onFileProgress);
  }

  @override
  Stream<List<TransferSession>> get sessionStream =>
      (_controller ??= StreamController<List<TransferSession>>.broadcast())
          .stream;

  @override
  List<TransferSession> get sessions => List.unmodifiable(_sessions);

  @override
  Future<String> connect({
    required String peerName,
    required String peerIp,
    required int peerPort,
    String pin = '',
    String deviceId = '',
  }) async {
    return _service.connect(
      peerName: peerName,
      peerIp: peerIp,
      peerPort: peerPort,
      pin: pin,
      deviceId: deviceId,
    );
  }

  @override
  Future<void> acceptConnection(String id) async {
    await _service.acceptConnection(id);
  }

  @override
  Future<void> rejectConnection(String id) async {
    await _service.rejectConnection(id);
  }

  @override
  Future<void> closeConnection(String id) async {
    await _service.closeConnection(id);
  }

  @override
  Future<void> sendFile({
    required String sessionId,
    required String filePath,
    int batchIndex = 0,
    int batchCount = 0,
    int batchTotalSize = 0,
    int batchTotalBytesTransferred = 0,
    String relativePath = '',
  }) async {
    await _service.sendFile(
      sessionId: sessionId,
      filePath: filePath,
      batchIndex: batchIndex,
      batchCount: batchCount,
      batchTotalSize: batchTotalSize,
      batchTotalBytesTransferred: batchTotalBytesTransferred,
      relativePath: relativePath,
    );
  }

  @override
  Future<void> cancelFileTransfer(String sessionId) async {
    await _service.cancelFileTransfer(sessionId);
  }

  @override
  Future<void> pauseFileTransfer(String sessionId) async {
    await _service.pauseFileTransfer(sessionId);
  }

  @override
  void removeSession(String sessionId) {
    _sessions.removeWhere((s) => s.id == sessionId);
    _loggedTerminalKey.remove(sessionId);
    _controller?.add(List.from(_sessions));
  }

  @override
  Future<void> sendClipboard({
    required String sessionId,
    required String content,
  }) async {
    await _service.sendClipboard(sessionId: sessionId, content: content);
  }

  @override
  Stream<ClipboardEvent> get clipboardEvents => _service.clipboardEvents;

  void _onConnectionEvent(ConnectionEvent event) {
    final statusStr = event.status.name;
    final dirStr = event.direction.name;

    final idx = _sessions.indexWhere((s) => s.id == event.sessionId);

    if (event.status == ConnectionStatus.closed) {
      // Keep an interrupted *outgoing* transfer in the list (as 'failed') so the
      // user can retry/resume it; the socket is gone but the file list isn't.
      // Everything else (finished, rejected, incoming) is removed as before.
      if (idx >= 0) {
        final s = _sessions[idx];
        final keepForRetry =
            s.direction == 'outgoing' &&
            (s.status == 'failed' ||
                s.status == 'transferring' ||
                s.status == 'paused');
        if (keepForRetry) {
          _sessions[idx] = s.copyWith(
            status: s.status == 'paused' ? 'paused' : 'failed',
          );
        } else {
          _sessions.removeAt(idx);
          _loggedTerminalKey.remove(event.sessionId);
        }
      }
    } else if (idx >= 0) {
      // Update in place so the accumulated per-session file log (and the active
      // transfer fields) survive status changes — e.g. the 'accepted' event a
      // receive fires on completion must not wipe the file we just logged.
      _sessions[idx] = _sessions[idx].copyWith(
        peerName: event.peerName,
        peerIp: event.peerIp,
        peerPort: event.peerPort,
        direction: dirStr,
        status: statusStr,
        peerId: event.peerId,
      );
    } else {
      _sessions.add(
        TransferSession(
          id: event.sessionId,
          peerName: event.peerName,
          peerIp: event.peerIp,
          peerPort: event.peerPort,
          direction: dirStr,
          status: statusStr,
          peerId: event.peerId,
        ),
      );
    }
    _controller?.add(List.from(_sessions));
  }

  void _onFileProgress(FileTransferProgress progress) {
    final existing = _sessions.indexWhere((s) => s.id == progress.sessionId);
    if (existing >= 0) {
      final sid = progress.sessionId;
      final fileDir = progress.fileDirection == ConnectionDirection.outgoing
          ? 'sent'
          : 'received';

      var session = _sessions[existing].copyWith(
        status: progress.status,
        fileName: progress.fileName,
        fileSize: progress.fileSize,
        bytesTransferred: progress.bytesTransferred,
        progress: progress.progress,
        speed: progress.speed,
        etaSeconds: progress.etaSeconds,
        batchCurrentIndex: progress.batchCurrentIndex,
        batchTotalCount: progress.batchTotalCount,
        batchTotalSize: progress.batchTotalSize,
        batchTotalBytesTransferred: progress.batchTotalBytesTransferred,
      );

      // Every fresh file starts with a 0-byte 'transferring' tick. Clearing the
      // dedup marker there lets a re-send of the same file be logged again,
      // while still collapsing duplicate terminal events for one transfer.
      if (progress.status == 'transferring' && progress.bytesTransferred == 0) {
        _loggedTerminalKey.remove(sid);
      }

      final isTerminal =
          progress.status == 'completed' ||
          progress.status == 'failed' ||
          progress.status == 'cancelled';

      if (isTerminal) {
        final key =
            '$fileDir|${progress.fileName}|${progress.fileSize}|${progress.status}';
        if (_loggedTerminalKey[sid] != key) {
          _loggedTerminalKey[sid] = key;
          session = session.copyWith(
            files: [
              ...session.files,
              SessionFile(
                fileName: progress.fileName,
                fileSize: progress.fileSize,
                direction: fileDir,
                status: progress.status,
                timestamp: DateTime.now(),
                filePath: progress.filePath,
              ),
            ],
          );
          // History label comes from the per-file direction, not the
          // connection direction — either peer can send once connected.
          onTransferComplete?.call(
            progress.fileName,
            progress.fileSize.toDouble(),
            session.peerName,
            session.peerIp,
            progress.status,
            progress.fileDirection.name,
            progress.filePath,
          );
        }
      }

      _sessions[existing] = session;
    }
    _controller?.add(List.from(_sessions));
  }

  void dispose() {
    _connectionSub?.cancel();
    _fileSub?.cancel();
    _controller?.close();
    _service.stop();
  }
}
