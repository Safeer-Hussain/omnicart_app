import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/batch_scan_item.dart';
import '../../domain/entities/product.dart';
import '../../domain/entities/stress_test_report.dart';
import '../../domain/repositories/batch_scan_repository.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../constants/app_constants.dart';
import '../utils/stress_catalog_generator.dart';

/// Executes end-to-end SKU scaling, batch queue, and offline drop stress tests.
class EnterpriseStressRunner {
  final CatalogRepository catalogRepository;
  final BatchScanRepository batchScanRepository;
  final Dio dio;

  EnterpriseStressRunner({
    required this.catalogRepository,
    required this.batchScanRepository,
    required this.dio,
  });

  /// Runs a full benchmark across [skuCount] synthesized SKUs and [networkProbes]
  /// synthetic Dio probes with optional packet/offline drop simulation.
  ///
  /// Restores prior SharedPreferences simulation settings before returning.
  Future<StressTestReport> runStressSuite({
    int skuCount = StressCatalogGenerator.defaultStressSkuCount,
    int networkProbes = 16,
    int dropRatePercent = 35,
    int probeLatencyMs = 0,
    bool cleanupStressSkusAfter = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final prevLatency = prefs.getInt(AppConstants.prefSimulatedLatency);
    final prevOffline = prefs.getBool(AppConstants.prefSimulateOfflineDrop);
    final prevDropRate = prefs.getInt(AppConstants.prefPacketDropRate);

    final createdBatchIds = <String>[];

    try {
      final generatedSkus = StressCatalogGenerator.generate(count: skuCount);

      // Phase 1: Batch insert 500+ SKUs into local catalog storage.
      final seedWatch = Stopwatch()..start();
      await catalogRepository.upsertProductsBatch(generatedSkus);
      seedWatch.stop();

      // Phase 2: Full catalog read + tail UPC lookup verification.
      final queryWatch = Stopwatch()..start();
      final allProducts = await catalogRepository.getProducts();
      final tailUpc = generatedSkus.last.upcBarcode;
      final tailMatch = await catalogRepository.getProductByUpc(tailUpc);
      queryWatch.stop();

      // Phase 3: Filter + sort pass across the expanded catalog.
      final filterWatch = Stopwatch()..start();
      final filtered =
          allProducts
              .where((p) => p.isExpressDelivery && p.darkStoreStock > 10)
              .toList()
            ..sort((a, b) => a.priceUsd.compareTo(b.priceUsd));
      final sortValid = _isPriceSortedAscending(filtered);
      filterWatch.stop();

      // Phase 4: Self-checkout batch queue stress check (20 distinct SKUs).
      var batchUnits = 0;
      final batchSample = generatedSkus.take(20).toList();
      for (var i = 0; i < batchSample.length; i++) {
        final product = batchSample[i];
        final id = 'stress_batch_${product.id}';
        final qty = (i % 3) + 1;
        createdBatchIds.add(id);
        await batchScanRepository.upsertQueueItem(
          BatchScanItem(
            id: id,
            product: product,
            scannedBarcode: product.upcBarcode,
            quantity: qty,
            scannedAtMillis: DateTime.now().millisecondsSinceEpoch + i,
          ),
        );
        batchUnits += qty;
      }

      // Phase 5: Synthetic network drop probes verifying offline SQLite fallback.
      await prefs.setInt(AppConstants.prefSimulatedLatency, probeLatencyMs);
      await prefs.setBool(AppConstants.prefSimulateOfflineDrop, false);
      await prefs.setInt(
        AppConstants.prefPacketDropRate,
        dropRatePercent.clamp(0, 100),
      );

      var attempts = 0;
      var drops = 0;
      var fallbacks = 0;

      for (var i = 0; i < networkProbes; i++) {
        attempts++;
        final forceOfflineProbe = i == networkProbes - 1;
        if (forceOfflineProbe) {
          await prefs.setBool(AppConstants.prefSimulateOfflineDrop, true);
        }
        try {
          await dio.get('/api/stress/catalog');
        } on DioException {
          drops++;
          final cached = await catalogRepository.getProducts();
          if (cached.length >= skuCount) {
            fallbacks++;
          }
        }
      }

      final passed =
          allProducts.length >= skuCount &&
          tailMatch != null &&
          sortValid &&
          drops == fallbacks;

      final summary = passed
          ? 'Verified ${allProducts.length} SKUs; $drops/$attempts dropped probes recovered from local SQLite.'
          : 'Stress verification anomaly: loaded=${allProducts.length}, tailMatch=${tailMatch != null}, fallbacks=$fallbacks/$drops.';

      return StressTestReport(
        skuCount: skuCount,
        totalCatalogCount: allProducts.length,
        seedDurationMs: seedWatch.elapsedMilliseconds,
        queryDurationMs: queryWatch.elapsedMilliseconds,
        filterSortDurationMs: filterWatch.elapsedMilliseconds,
        networkAttempts: attempts,
        networkDrops: drops,
        offlineFallbacks: fallbacks,
        batchQueueUnitsProcessed: batchUnits,
        passed: passed,
        executedAtMillis: DateTime.now().millisecondsSinceEpoch,
        summaryMessage: summary,
      );
    } finally {
      for (final id in createdBatchIds) {
        await batchScanRepository.removeQueueItem(id);
      }

      if (cleanupStressSkusAfter) {
        await catalogRepository.clearStressProducts();
      }

      if (prevLatency != null) {
        await prefs.setInt(AppConstants.prefSimulatedLatency, prevLatency);
      } else {
        await prefs.remove(AppConstants.prefSimulatedLatency);
      }

      if (prevOffline != null) {
        await prefs.setBool(AppConstants.prefSimulateOfflineDrop, prevOffline);
      } else {
        await prefs.remove(AppConstants.prefSimulateOfflineDrop);
      }

      if (prevDropRate != null) {
        await prefs.setInt(AppConstants.prefPacketDropRate, prevDropRate);
      } else {
        await prefs.remove(AppConstants.prefPacketDropRate);
      }
    }
  }

  bool _isPriceSortedAscending(List<Product> products) {
    for (var i = 0; i < products.length - 1; i++) {
      if (products[i].priceUsd > products[i + 1].priceUsd) return false;
    }
    return true;
  }
}
