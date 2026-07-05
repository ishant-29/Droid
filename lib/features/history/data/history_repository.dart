import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../domain/entities/transfer_record.dart';
import '../../../core/utils/logger.dart';

const String _tag = 'HistoryRepo';
const String _fileName = 'droid_history.json';

class HistoryRepository {
  Future<List<TransferRecord>> load() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_fileName');
      if (!await file.exists()) return [];

      final contents = await file.readAsString();
      final list = jsonDecode(contents) as List<dynamic>;
      return list.map((item) {
        final json = item as Map<String, dynamic>;
        return TransferRecord(
          id: json['id'] as String? ?? '',
          fileName: json['fileName'] as String? ?? '',
          fileSize: (json['fileSize'] as num?)?.toDouble() ?? 0.0,
          timestamp:
              DateTime.tryParse(json['timestamp'] as String? ?? '') ??
              DateTime.now(),
          status: json['status'] as String? ?? 'Completed',
          direction: json['direction'] as String? ?? 'Sent',
          peerName: json['peerName'] as String? ?? '',
          peerIp: json['peerIp'] as String? ?? '',
          filePath: json['filePath'] as String? ?? '',
        );
      }).toList();
    } catch (e) {
      Logger.warning(_tag, 'Failed to load history', '$e');
      return [];
    }
  }

  Future<void> save(List<TransferRecord> records) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_fileName');
      final list = records
          .map(
            (r) => {
              'id': r.id,
              'fileName': r.fileName,
              'fileSize': r.fileSize,
              'timestamp': r.timestamp.toIso8601String(),
              'status': r.status,
              'direction': r.direction,
              'peerName': r.peerName,
              'peerIp': r.peerIp,
              'filePath': r.filePath,
            },
          )
          .toList();
      await file.writeAsString(jsonEncode(list));
    } catch (e, st) {
      Logger.error(_tag, 'Failed to save history', e, st);
    }
  }
}
