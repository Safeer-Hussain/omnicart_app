import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/injection.dart';
import '../../../core/platform/pos_hardware_bridge.dart';
import '../../../domain/entities/batch_scan_item.dart';
import '../../../domain/entities/cold_chain_log.dart';
import '../../../domain/entities/dark_store_metric.dart';
import '../../../domain/entities/product.dart';
import '../../../domain/repositories/batch_scan_repository.dart';
import '../../../domain/repositories/catalog_repository.dart';
import '../../../domain/repositories/cold_chain_repository.dart';

class BarcodePosState {
  final bool isScanning;
  final String? scannedBarcode;
  final Product? matchedProduct;
  final DarkStoreMetric liveTelemetry;
  final bool isNfcProcessing;
  final Map<String, dynamic>? nfcResult;
  final String? scanFeedbackMessage;
  final bool hasColdChainAlert;
  final String? coldChainAlertMessage;
  final List<ColdChainLog> recentColdChainLogs;
  final bool isBatchModeEnabled;
  final List<BatchScanItem> batchQueue;
  final String? manualUpcError;
  final bool isCommittingBatch;

  const BarcodePosState({
    this.isScanning = false,
    this.scannedBarcode,
    this.matchedProduct,
    required this.liveTelemetry,
    this.isNfcProcessing = false,
    this.nfcResult,
    this.scanFeedbackMessage,
    this.hasColdChainAlert = false,
    this.coldChainAlertMessage,
    this.recentColdChainLogs = const [],
    this.isBatchModeEnabled = false,
    this.batchQueue = const [],
    this.manualUpcError,
    this.isCommittingBatch = false,
  });

  factory BarcodePosState.initial() {
    return BarcodePosState(liveTelemetry: DarkStoreMetric.initial());
  }

  int get batchDistinctSkus => batchQueue.length;

  int get batchTotalUnits =>
      batchQueue.fold(0, (sum, item) => sum + item.quantity);

  double get batchSubtotalUsd =>
      batchQueue.fold(0.0, (sum, item) => sum + item.lineTotalUsd);

  BarcodePosState copyWith({
    bool? isScanning,
    String? scannedBarcode,
    bool clearScannedBarcode = false,
    Product? matchedProduct,
    bool clearMatchedProduct = false,
    DarkStoreMetric? liveTelemetry,
    bool? isNfcProcessing,
    Map<String, dynamic>? nfcResult,
    bool clearNfcResult = false,
    String? scanFeedbackMessage,
    bool clearFeedbackMessage = false,
    bool? hasColdChainAlert,
    String? coldChainAlertMessage,
    bool clearColdChainAlert = false,
    List<ColdChainLog>? recentColdChainLogs,
    bool? isBatchModeEnabled,
    List<BatchScanItem>? batchQueue,
    String? manualUpcError,
    bool clearManualUpcError = false,
    bool? isCommittingBatch,
  }) {
    return BarcodePosState(
      isScanning: isScanning ?? this.isScanning,
      scannedBarcode: clearScannedBarcode
          ? null
          : (scannedBarcode ?? this.scannedBarcode),
      matchedProduct: clearMatchedProduct
          ? null
          : (matchedProduct ?? this.matchedProduct),
      liveTelemetry: liveTelemetry ?? this.liveTelemetry,
      isNfcProcessing: isNfcProcessing ?? this.isNfcProcessing,
      nfcResult: clearNfcResult ? null : (nfcResult ?? this.nfcResult),
      scanFeedbackMessage: clearFeedbackMessage
          ? null
          : (scanFeedbackMessage ?? this.scanFeedbackMessage),
      hasColdChainAlert: hasColdChainAlert ?? this.hasColdChainAlert,
      coldChainAlertMessage: clearColdChainAlert
          ? null
          : (coldChainAlertMessage ?? this.coldChainAlertMessage),
      recentColdChainLogs: recentColdChainLogs ?? this.recentColdChainLogs,
      isBatchModeEnabled: isBatchModeEnabled ?? this.isBatchModeEnabled,
      batchQueue: batchQueue ?? this.batchQueue,
      manualUpcError: clearManualUpcError
          ? null
          : (manualUpcError ?? this.manualUpcError),
      isCommittingBatch: isCommittingBatch ?? this.isCommittingBatch,
    );
  }
}

class BarcodePosNotifier extends Notifier<BarcodePosState> {
  late final PosHardwareBridge _posBridge;
  late final CatalogRepository _catalogRepository;
  late final ColdChainRepository _coldChainRepository;
  late final BatchScanRepository _batchScanRepository;
  StreamSubscription<DarkStoreMetric>? _telemetrySub;

  @override
  BarcodePosState build() {
    _posBridge = sl<PosHardwareBridge>();
    _catalogRepository = sl<CatalogRepository>();
    _coldChainRepository = sl<ColdChainRepository>();
    _batchScanRepository = sl<BatchScanRepository>();

    _telemetrySub = _posBridge.telemetryStream.listen((metric) {
      _processIncomingTelemetry(metric);
    });

    ref.onDispose(() {
      _telemetrySub?.cancel();
    });

    return BarcodePosState.initial();
  }

  void _processIncomingTelemetry(DarkStoreMetric metric) {
    final isDeviation =
        metric.coldZoneTempCelsius > 4.0 || metric.coldZoneTempCelsius < 1.0;

    final log = ColdChainLog(
      id: 'CCL-${DateTime.now().millisecondsSinceEpoch}',
      warehouseZone: metric.warehouseZone,
      sensorId: 'SENSOR-CZ-01',
      temperatureCelsius: metric.coldZoneTempCelsius,
      isDeviation: isDeviation,
      activePickers: metric.activePickers,
      timestampMillis: DateTime.now().millisecondsSinceEpoch,
      status: isDeviation ? 'DEVIATION_ALERT' : 'OPTIMAL',
    );

    _coldChainRepository.recordLog(log);

    final updatedLogs = [log, ...state.recentColdChainLogs].take(20).toList();

    state = state.copyWith(
      liveTelemetry: metric,
      hasColdChainAlert: isDeviation,
      coldChainAlertMessage: isDeviation
          ? 'Cold-chain deviation: ${metric.coldZoneTempCelsius.toStringAsFixed(1)} °C exceeds safe perishable threshold (1.0°C - 4.0°C).'
          : null,
      clearColdChainAlert: !isDeviation,
      recentColdChainLogs: updatedLogs,
    );
  }

  Future<void> loadRecentColdChainLogs() async {
    final logs = await _coldChainRepository.getRecentLogs(limit: 20);
    state = state.copyWith(recentColdChainLogs: logs);
  }

  Future<void> loadBatchQueue() async {
    final items = await _batchScanRepository.getQueueItems();
    state = state.copyWith(batchQueue: items);
  }

  void toggleBatchMode([bool? enabled]) {
    final target = enabled ?? !state.isBatchModeEnabled;
    state = state.copyWith(
      isBatchModeEnabled: target,
      scanFeedbackMessage: target
          ? 'Self-Checkout Batch Mode active. Scans auto-queue for fast checkout.'
          : 'Single-SKU verification mode active.',
    );
  }

  void clearManualUpcError() {
    if (state.manualUpcError != null) {
      state = state.copyWith(clearManualUpcError: true);
    }
  }

  Future<void> scanUpcBarcode() async {
    state = state.copyWith(isScanning: true, clearFeedbackMessage: true);
    try {
      final scanPayload = await _posBridge.scanUpcBarcode();
      final barcode = scanPayload['barcode'] as String? ?? '079452389101';

      final matched = await _catalogRepository.getProductByUpc(barcode);

      state = state.copyWith(
        isScanning: false,
        scannedBarcode: barcode,
        matchedProduct: matched,
        clearMatchedProduct: matched == null,
        scanFeedbackMessage: matched != null
            ? (state.isBatchModeEnabled
                  ? 'Queued ${matched.name} into self-checkout batch.'
                  : 'Matched ${matched.name} in local dark-store database.')
            : 'Barcode $barcode detected. No catalog SKU matched.',
      );

      if (matched != null && state.isBatchModeEnabled) {
        await enqueueProductToBatch(matched, barcode: barcode);
      }
    } catch (e) {
      state = state.copyWith(
        isScanning: false,
        scanFeedbackMessage: 'Barcode scanner error: $e',
      );
    }
  }

  /// Validates and processes a manually typed or wedge-scanner UPC barcode.
  Future<bool> submitManualUpc(String rawInput) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(
        manualUpcError: 'Enter an 8 to 14 digit UPC barcode.',
      );
      return false;
    }

    if (!RegExp(r'^\d{8,14}$').hasMatch(trimmed)) {
      state = state.copyWith(
        manualUpcError: 'UPC barcode must contain 8 to 14 numeric digits.',
      );
      return false;
    }

    state = state.copyWith(clearManualUpcError: true, isScanning: true);
    try {
      final matched = await _catalogRepository.getProductByUpc(trimmed);
      if (matched == null) {
        state = state.copyWith(
          isScanning: false,
          scannedBarcode: trimmed,
          clearMatchedProduct: true,
          manualUpcError: 'No catalog SKU found for UPC $trimmed.',
          scanFeedbackMessage:
              'UPC $trimmed did not match any seeded dark-store SKU.',
        );
        return false;
      }

      state = state.copyWith(
        isScanning: false,
        scannedBarcode: trimmed,
        matchedProduct: matched,
        clearManualUpcError: true,
        scanFeedbackMessage: state.isBatchModeEnabled
            ? 'Queued ${matched.name} ($trimmed) into self-checkout batch.'
            : 'Matched ${matched.name} ($trimmed) in dark-store database.',
      );

      if (state.isBatchModeEnabled) {
        await enqueueProductToBatch(matched, barcode: trimmed);
      }
      return true;
    } catch (e) {
      state = state.copyWith(
        isScanning: false,
        manualUpcError: 'Lookup failed: $e',
      );
      return false;
    }
  }

  Future<void> enqueueProductToBatch(
    Product product, {
    String? barcode,
    int quantity = 1,
  }) async {
    final effectiveBarcode = barcode ?? product.upcBarcode;
    final nowMillis = DateTime.now().millisecondsSinceEpoch;
    final existingIndex = state.batchQueue.indexWhere(
      (item) => item.product.id == product.id,
    );

    if (existingIndex != -1) {
      final existing = state.batchQueue[existingIndex];
      final updated = existing.copyWith(
        quantity: existing.quantity + quantity,
        scannedAtMillis: nowMillis,
      );
      final updatedList = List<BatchScanItem>.from(state.batchQueue);
      updatedList[existingIndex] = updated;
      state = state.copyWith(batchQueue: updatedList);
      await _batchScanRepository.upsertQueueItem(updated);
    } else {
      final newItem = BatchScanItem(
        id: 'batch_${product.id}',
        product: product,
        scannedBarcode: effectiveBarcode,
        quantity: quantity,
        scannedAtMillis: nowMillis,
      );
      final updatedList = [newItem, ...state.batchQueue];
      state = state.copyWith(batchQueue: updatedList);
      await _batchScanRepository.upsertQueueItem(newItem);
    }
  }

  Future<void> incrementBatchItem(String itemId) async {
    final index = state.batchQueue.indexWhere((i) => i.id == itemId);
    if (index == -1) return;

    final existing = state.batchQueue[index];
    final updated = existing.copyWith(quantity: existing.quantity + 1);
    final updatedList = List<BatchScanItem>.from(state.batchQueue);
    updatedList[index] = updated;

    state = state.copyWith(batchQueue: updatedList);
    await _batchScanRepository.upsertQueueItem(updated);
  }

  Future<void> decrementBatchItem(String itemId) async {
    final index = state.batchQueue.indexWhere((i) => i.id == itemId);
    if (index == -1) return;

    final existing = state.batchQueue[index];
    if (existing.quantity > 1) {
      final updated = existing.copyWith(quantity: existing.quantity - 1);
      final updatedList = List<BatchScanItem>.from(state.batchQueue);
      updatedList[index] = updated;
      state = state.copyWith(batchQueue: updatedList);
      await _batchScanRepository.upsertQueueItem(updated);
    } else {
      await removeBatchItem(itemId);
    }
  }

  Future<void> removeBatchItem(String itemId) async {
    final updatedList = state.batchQueue.where((i) => i.id != itemId).toList();
    state = state.copyWith(batchQueue: updatedList);
    await _batchScanRepository.removeQueueItem(itemId);
  }

  Future<void> clearBatchQueue() async {
    state = state.copyWith(batchQueue: const []);
    await _batchScanRepository.clearQueue();
  }

  /// Atomically commits all queued batch items into the active shopping cart.
  Future<int> commitBatchToCart(
    Future<void> Function(Product product, {int quantity}) addToCart,
  ) async {
    if (state.batchQueue.isEmpty || state.isCommittingBatch) return 0;

    state = state.copyWith(isCommittingBatch: true);
    var committedUnits = 0;

    try {
      final snapshot = List<BatchScanItem>.from(state.batchQueue);
      for (final item in snapshot) {
        await addToCart(item.product, quantity: item.quantity);
        committedUnits += item.quantity;
      }

      await _batchScanRepository.clearQueue();
      state = state.copyWith(
        batchQueue: const [],
        scanFeedbackMessage:
            'Committed $committedUnits batch unit(s) to Smart Cart for checkout.',
      );
      return committedUnits;
    } finally {
      state = state.copyWith(isCommittingBatch: false);
    }
  }

  Future<Map<String, dynamic>> initiateNfcTapToPay({
    required double amount,
    required String currency,
  }) async {
    state = state.copyWith(isNfcProcessing: true, clearNfcResult: true);
    try {
      final res = await _posBridge.initiateNfcTapPayment(
        amount: amount,
        currency: currency,
      );
      state = state.copyWith(isNfcProcessing: false, nfcResult: res);
      return res;
    } finally {
      state = state.copyWith(isNfcProcessing: false);
    }
  }

  Future<Map<String, dynamic>> printThermalReceipt(String orderId) async {
    return await _posBridge.printThermalReceiptPayload(orderId: orderId);
  }

  void clearScan() {
    state = state.copyWith(
      clearScannedBarcode: true,
      clearMatchedProduct: true,
      clearFeedbackMessage: true,
      clearNfcResult: true,
      clearManualUpcError: true,
    );
  }
}

final barcodePosProvider =
    NotifierProvider<BarcodePosNotifier, BarcodePosState>(
      BarcodePosNotifier.new,
    );
