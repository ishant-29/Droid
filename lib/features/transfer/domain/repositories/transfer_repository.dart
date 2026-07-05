import '../services/transfer_service.dart';
import 'dart:async';
import '../entities/transfer_session.dart';

abstract class TransferRepository {
  Stream<List<TransferSession>> get sessionStream;
  List<TransferSession> get sessions;
  Future<String> connect({
    required String peerName,
    required String peerIp,
    required int peerPort,
    String pin = '',
    String deviceId = '',
  });
  Future<void> acceptConnection(String id);
  Future<void> rejectConnection(String id);
  Future<void> closeConnection(String id);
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
  Future<void> pauseFileTransfer(String sessionId);
  void removeSession(String sessionId);
  Future<void> sendClipboard({
    required String sessionId,
    required String content,
  });
  Stream<ClipboardEvent> get clipboardEvents;
}
