import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/injection.dart';
import '../../core/services/enterprise_stress_runner.dart';
import '../../core/utils/stress_catalog_generator.dart';
import '../../domain/entities/stress_test_report.dart';
import '../../domain/repositories/batch_scan_repository.dart';
import '../../domain/repositories/catalog_repository.dart';

/// Holds live status and latest benchmark report for the stress harness UI.
class StressTestState {
  final bool isRunning;
  final StressTestReport? lastReport;
  final int injectedStressSkuCount;
  final String? errorMessage;

  const StressTestState({
    this.isRunning = false,
    this.lastReport,
    this.injectedStressSkuCount = 0,
    this.errorMessage,
  });

  StressTestState copyWith({
    bool? isRunning,
    StressTestReport? lastReport,
    int? injectedStressSkuCount,
    String? errorMessage,
    bool clearError = false,
  }) {
    return StressTestState(
      isRunning: isRunning ?? this.isRunning,
      lastReport: lastReport ?? this.lastReport,
      injectedStressSkuCount:
          injectedStressSkuCount ?? this.injectedStressSkuCount,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Coordinates 500+ SKU seeding, cleanup, and offline drop stress benchmarks.
class StressTestNotifier extends Notifier<StressTestState> {
  late final CatalogRepository _catalogRepository;
  late final BatchScanRepository _batchScanRepository;
  late final Dio _dio;

  @override
  StressTestState build() {
    _catalogRepository = sl<CatalogRepository>();
    _batchScanRepository = sl<BatchScanRepository>();
    _dio = sl<Dio>();
    return const StressTestState();
  }

  Future<StressTestReport?> runStressSuite({
    int skuCount = StressCatalogGenerator.defaultStressSkuCount,
    int networkProbes = 16,
    int dropRatePercent = 35,
  }) async {
    if (state.isRunning) return state.lastReport;
    state = state.copyWith(isRunning: true, clearError: true);
    try {
      final runner = EnterpriseStressRunner(
        catalogRepository: _catalogRepository,
        batchScanRepository: _batchScanRepository,
        dio: _dio,
      );
      final report = await runner.runStressSuite(
        skuCount: skuCount,
        networkProbes: networkProbes,
        dropRatePercent: dropRatePercent,
        probeLatencyMs: 0,
        cleanupStressSkusAfter: state.injectedStressSkuCount == 0,
      );
      state = state.copyWith(lastReport: report);
      return report;
    } catch (e) {
      state = state.copyWith(errorMessage: 'Stress suite error: $e');
      return null;
    } finally {
      state = state.copyWith(isRunning: false);
    }
  }

  Future<int> injectStressSkus({
    int count = StressCatalogGenerator.defaultStressSkuCount,
  }) async {
    state = state.copyWith(isRunning: true, clearError: true);
    try {
      final generated = StressCatalogGenerator.generate(count: count);
      await _catalogRepository.upsertProductsBatch(generated);
      state = state.copyWith(injectedStressSkuCount: count);
      return count;
    } catch (e) {
      state = state.copyWith(errorMessage: 'SKU injection failed: $e');
      return 0;
    } finally {
      state = state.copyWith(isRunning: false);
    }
  }

  Future<int> restoreStandardCatalog() async {
    state = state.copyWith(isRunning: true, clearError: true);
    try {
      final removed = await _catalogRepository.clearStressProducts();
      state = state.copyWith(injectedStressSkuCount: 0);
      return removed;
    } catch (e) {
      state = state.copyWith(errorMessage: 'Catalog restore failed: $e');
      return 0;
    } finally {
      state = state.copyWith(isRunning: false);
    }
  }
}

final stressTestProvider =
    NotifierProvider<StressTestNotifier, StressTestState>(
      StressTestNotifier.new,
    );
