import '../entities/batch_scan_item.dart';

/// Persists and manages queued items scanned in POS batch self-checkout mode.
abstract class BatchScanRepository {
  Future<List<BatchScanItem>> getQueueItems();
  Future<void> upsertQueueItem(BatchScanItem item);
  Future<void> removeQueueItem(String id);
  Future<void> clearQueue();
}
