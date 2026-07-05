import 'session_file.dart';

class TransferSession {
  final String id;
  final String peerName;
  final String peerIp;
  final int peerPort;
  final String direction;
  final String status;
  final String? fileName;
  final int fileSize;
  final int bytesTransferred;
  final double progress;
  final double speed;
  final int etaSeconds;
  final String peerId;

  // Multi-file batch progress tracking
  final int batchCurrentIndex;
  final int batchTotalCount;
  final int batchTotalSize;
  final int batchTotalBytesTransferred;

  /// Log of every file sent and received on this connection this session,
  /// in arrival order (oldest first).
  final List<SessionFile> files;

  const TransferSession({
    required this.id,
    required this.peerName,
    required this.peerIp,
    required this.peerPort,
    required this.direction,
    required this.status,
    this.fileName,
    this.fileSize = 0,
    this.bytesTransferred = 0,
    this.progress = 0.0,
    this.speed = 0.0,
    this.etaSeconds = 0,
    this.files = const [],
    this.batchCurrentIndex = 0,
    this.batchTotalCount = 0,
    this.batchTotalSize = 0,
    this.batchTotalBytesTransferred = 0,
    this.peerId = '',
  });

  TransferSession copyWith({
    String? id,
    String? peerName,
    String? peerIp,
    int? peerPort,
    String? direction,
    String? status,
    String? fileName,
    int? fileSize,
    int? bytesTransferred,
    double? progress,
    double? speed,
    int? etaSeconds,
    List<SessionFile>? files,
    int? batchCurrentIndex,
    int? batchTotalCount,
    int? batchTotalSize,
    int? batchTotalBytesTransferred,
    String? peerId,
  }) {
    return TransferSession(
      id: id ?? this.id,
      peerName: peerName ?? this.peerName,
      peerIp: peerIp ?? this.peerIp,
      peerPort: peerPort ?? this.peerPort,
      direction: direction ?? this.direction,
      status: status ?? this.status,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      bytesTransferred: bytesTransferred ?? this.bytesTransferred,
      progress: progress ?? this.progress,
      speed: speed ?? this.speed,
      etaSeconds: etaSeconds ?? this.etaSeconds,
      files: files ?? this.files,
      batchCurrentIndex: batchCurrentIndex ?? this.batchCurrentIndex,
      batchTotalCount: batchTotalCount ?? this.batchTotalCount,
      batchTotalSize: batchTotalSize ?? this.batchTotalSize,
      batchTotalBytesTransferred:
          batchTotalBytesTransferred ?? this.batchTotalBytesTransferred,
      peerId: peerId ?? this.peerId,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is TransferSession &&
            runtimeType == other.runtimeType &&
            id == other.id;
  }

  @override
  int get hashCode => id.hashCode;
}
