import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/transfer_record.dart';
import '../../data/history_repository.dart';
import '../../../../core/utils/logger.dart';

const String _tag = 'History';

final historyRepositoryProvider = Provider<HistoryRepository>((ref) {
  return HistoryRepository();
});

class HistoryNotifier extends StateNotifier<List<TransferRecord>> {
  final HistoryRepository _repository;
  Future<void>? _loadFuture;

  /// Newest-first cap so the JSON file can't grow without bound.
  static const int maxRecords = 500;

  HistoryNotifier(this._repository) : super([]);

  Future<void> load() => _loadFuture ??= _doLoad();

  Future<void> _doLoad() async {
    try {
      state = await _repository.load();
      Logger.info(_tag, 'History loaded: ${state.length} records');
    } catch (e, st) {
      Logger.error(_tag, 'Failed to load history', e, st);
    }
  }

  Future<void> addRecord(TransferRecord record) async {
    // A transfer can finish while the startup load is still reading the file;
    // appending before it lands would let the load overwrite this record (and
    // the interim save would wipe the file down to one entry). Wait it out.
    await load();
    if (!mounted) return;
    var next = [record, ...state];
    if (next.length > maxRecords) {
      next = next.sublist(0, maxRecords);
    }
    state = next;
    _repository.save(state);
    Logger.info(_tag, 'Record added: ${record.fileName}');
  }

  void clearHistory() {
    // Supersede any in-flight startup load so it can't resurrect the
    // just-cleared records into state after this returns.
    _loadFuture = Future.value();
    state = [];
    _repository.save(state);
    Logger.info(_tag, 'History cleared');
  }
}

final historyProvider =
    StateNotifierProvider<HistoryNotifier, List<TransferRecord>>((ref) {
      final repository = ref.watch(historyRepositoryProvider);
      return HistoryNotifier(repository);
    });
