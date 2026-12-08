import '../../domain/entities/batch_scan_item.dart';
import '../../domain/repositories/batch_scan_repository.dart';
import '../datasources/local_database.dart';

/// SQLite-backed implementation of [BatchScanRepository].
class BatchScanRepositoryImpl implements BatchScanRepository {
  final AppDatabase database;

  BatchScanRepositoryImpl({required this.database});

  @override
  Future<List<BatchScanItem>> getQueueItems() async {
    return await database.getBatchScanItems();
  }

  @override
  Future<void> upsertQueueItem(BatchScanItem item) async {
    await database.upsertBatchScanItem(item);
  }

  @override
  Future<void> removeQueueItem(String id) async {
    await database.removeBatchScanItem(id);
  }

  @override
  Future<void> clearQueue() async {
    await database.clearBatchScanQueue();
  }
}
