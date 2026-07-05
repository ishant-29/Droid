import 'dart:async';

enum ConnectionStatus { pending, accepted, rejected, closed }

enum ConnectionDirection { outgoing, incoming }

class ConnectionEvent {
  final String sessionId;
  final String peerName;
  final String peerIp;
  final int peerPort;
  final ConnectionStatus status;
  final ConnectionDirection direction;
  final String peerId;

  const ConnectionEvent({
    required this.sessionId,
    required this.peerName,
    required this.peerIp,
    required this.peerPort,
    required this.status,
    required this.direction,
    this.peerId = '',
  });
}

class ClipboardEvent {
  final String sessionId;
  final String content;
  final String originDeviceId;

  const ClipboardEvent({
    required this.sessionId,
    required this.content,
    required this.originDeviceId,
  });
}

class FileTransferProgress {
  final String sessionId;
  final String fileName;
  final int fileSize;
  final int bytesTransferred;
  final double progress;
  final double speed;
  final int etaSeconds;
  final String status;
  final String? error;

  // Multi-file batch progress tracking
  final int batchCurrentIndex;
  final int batchTotalCount;
  final int batchTotalSize;
  final int batchTotalBytesTransferred;

  /// Whether this event describes a file we are sending (outgoing) or
  /// receiving (incoming). Independent of the connection's own direction so a
  /// receiver that sends a file back is tagged correctly.
  final ConnectionDirection fileDirection;

  /// Local absolute path of the file (source path when sending, landed path
  /// when received). Empty when unknown; used by the UI for thumbnails.
  final String filePath;

  const FileTransferProgress({
    required this.sessionId,
    required this.fileName,
    required this.fileSize,
    required this.bytesTransferred,
    required this.progress,
    required this.speed,
    required this.etaSeconds,
    required this.status,
    required this.fileDirection,
    this.filePath = '',
    this.error,
    this.batchCurrentIndex = 0,
    this.batchTotalCount = 0,
    this.batchTotalSize = 0,
    this.batchTotalBytesTransferred = 0,
  });
}

abstract class TransferService {
  int get port;
  bool get isRunning;

  /// Whether the running server negotiated TLS (vs. plain TCP fallback).
  bool get isSecure;
  String get requiredPin;
  set requiredPin(String pin);

  /// Directory where incoming files are written. Empty values are ignored
  /// (the service keeps its current/default directory).
  set saveDirectory(String path);
  set localDeviceId(String id);
  Stream<ConnectionEvent> get connectionEvents;
  Stream<FileTransferProgress> get fileProgress;
  Stream<ClipboardEvent> get clipboardEvents;
  Future<void> start({int port = 0});
  Future<void> stop();
  Future<String> connect({
    required String peerName,
    required String peerIp,
    required int peerPort,
    String pin = '',
    String deviceId = '',
  });
  Future<void> acceptConnection(String sessionId);
  Future<void> rejectConnection(String sessionId);
  Future<void> closeConnection(String sessionId);
  Future<void> sendFile({
    required String sessionId,
    required String filePath,
    int batchIndex = 0,
    int batchCount = 0,
    int batchTotalSize = 0,
    int batchTotalBytesTransferred = 0,
    String relativePath = '',
  });
  Future<void> cancelFileTransfer(String sessionId);

  /// Sender-side pause: aborts the in-flight stream and drops the connection
  /// so the receiver keeps its partial (resume path). The session is marked
  /// 'paused'; resuming reconnects and re-sends the batch, which the wire
  /// protocol continues from the receiver's byte offset.
  Future<void> pauseFileTransfer(String sessionId);
  Future<void> sendClipboard({
    required String sessionId,
    required String content,
  });
}
