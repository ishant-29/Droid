class TransferRecord {
  final String id;
  final String fileName;
  final double fileSize;
  final DateTime timestamp;
  final String status; // 'Completed', 'Failed', 'Cancelled'
  final String direction; // 'Sent', 'Received'
  final String peerName;
  final String peerIp;

  /// Local absolute path (source when sent, landed path when received).
  /// Empty when unknown; used for thumbnails and open-file actions.
  final String filePath;

  const TransferRecord({
    required this.id,
    required this.fileName,
    required this.fileSize,
    required this.timestamp,
    required this.status,
    required this.direction,
    required this.peerName,
    required this.peerIp,
    this.filePath = '',
  });

  TransferRecord copyWith({
    String? id,
    String? fileName,
    double? fileSize,
    DateTime? timestamp,
    String? status,
    String? direction,
    String? peerName,
    String? peerIp,
    String? filePath,
  }) {
    return TransferRecord(
      id: id ?? this.id,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      timestamp: timestamp ?? this.timestamp,
      status: status ?? this.status,
      direction: direction ?? this.direction,
      peerName: peerName ?? this.peerName,
      peerIp: peerIp ?? this.peerIp,
      filePath: filePath ?? this.filePath,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is TransferRecord &&
            runtimeType == other.runtimeType &&
            id == other.id;
  }

  @override
  int get hashCode => id.hashCode;
}
