/// Immutable metrics summary produced by an enterprise stress test run.
class StressTestReport {
  final int skuCount;
  final int totalCatalogCount;
  final int seedDurationMs;
  final int queryDurationMs;
  final int filterSortDurationMs;
  final int networkAttempts;
  final int networkDrops;
  final int offlineFallbacks;
  final int batchQueueUnitsProcessed;
  final bool passed;
  final int executedAtMillis;
  final String summaryMessage;

  const StressTestReport({
    required this.skuCount,
    required this.totalCatalogCount,
    required this.seedDurationMs,
    required this.queryDurationMs,
    required this.filterSortDurationMs,
    required this.networkAttempts,
    required this.networkDrops,
    required this.offlineFallbacks,
    required this.batchQueueUnitsProcessed,
    required this.passed,
    required this.executedAtMillis,
    required this.summaryMessage,
  });

  double get dropRatePercent {
    if (networkAttempts <= 0) return 0.0;
    return (networkDrops / networkAttempts) * 100.0;
  }

  int get totalDurationMs =>
      seedDurationMs + queryDurationMs + filterSortDurationMs;
}
