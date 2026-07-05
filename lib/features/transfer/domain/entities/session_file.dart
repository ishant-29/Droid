/// One file exchanged during a connection session — sent or received,
/// regardless of who opened the connection. Accumulated in
/// [TransferSession.files] so a connection keeps a full log of its transfers.
class SessionFile {
  final String fileName;
  final int fileSize;

  /// 'sent' | 'received'
  final String direction;

  /// 'completed' | 'failed' | 'cancelled'
  final String status;

  final DateTime timestamp;

  /// Local absolute path (source when sent, landed path when received).
  /// Empty when unknown; used for thumbnails and open-file actions.
  final String filePath;

  const SessionFile({
    required this.fileName,
    required this.fileSize,
    required this.direction,
    required this.status,
    required this.timestamp,
    this.filePath = '',
  });
}
