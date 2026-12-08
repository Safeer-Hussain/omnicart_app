import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omni_cart_app/core/constants/seeded_catalog.dart';
import 'package:omni_cart_app/core/di/injection.dart';
import 'package:omni_cart_app/domain/repositories/batch_scan_repository.dart';
import 'package:omni_cart_app/presentation/barcode_pos/notifiers/barcode_pos_notifier.dart';
import 'package:omni_cart_app/presentation/cart_checkout/notifiers/cart_notifier.dart';

import '../helpers/mock_repositories.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    registerMockServices();
  });

  test(
    'BarcodePosNotifier initializes with default telemetry and idle state',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final state = container.read(barcodePosProvider);

      expect(state.isScanning, isFalse);
      expect(state.isNfcProcessing, isFalse);
      expect(state.isBatchModeEnabled, isFalse);
      expect(state.batchQueue, isEmpty);
      expect(state.scannedBarcode, isNull);
      expect(state.matchedProduct, isNull);
      expect(state.liveTelemetry.activePickers, greaterThanOrEqualTo(0));
      expect(state.liveTelemetry.nfcTerminalReady, isTrue);
    },
  );

  test(
    'BarcodePosNotifier scans UPC barcode and matches catalog product',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(barcodePosProvider.notifier);
      await notifier.scanUpcBarcode();

      final state = container.read(barcodePosProvider);
      expect(state.isScanning, isFalse);
      expect(state.scannedBarcode, isNotNull);
      expect(state.matchedProduct, isNotNull);
      expect(state.scanFeedbackMessage, contains('Matched'));

      notifier.clearScan();
      final clearedState = container.read(barcodePosProvider);
      expect(clearedState.scannedBarcode, isNull);
      expect(clearedState.matchedProduct, isNull);
      expect(clearedState.scanFeedbackMessage, isNull);
    },
  );

  test(
    'BarcodePosNotifier initiates NFC tap payment and resets processing state',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(barcodePosProvider.notifier);
      final res = await notifier.initiateNfcTapToPay(
        amount: 149.99,
        currency: 'USD',
      );

      expect(res['status'], 'APPROVED');
      expect(res['authCode'], startsWith('AUTH-'));
      expect(res['amount'], 149.99);

      final state = container.read(barcodePosProvider);
      expect(state.isNfcProcessing, isFalse);
      expect(state.nfcResult, isNotNull);
    },
  );

  test(
    'BarcodePosNotifier triggers thermal receipt payload generation',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(barcodePosProvider.notifier);
      final receipt = await notifier.printThermalReceipt('ORD-8821');

      expect(receipt['status'], 'PRINTED');
      expect(receipt['orderId'], 'ORD-8821');
      expect(receipt['cutterState'], 'PARTIAL_CUT_COMPLETE');
    },
  );

  test('BarcodePosNotifier loads cold chain logs and maintains telemetry integrity', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(barcodePosProvider.notifier);
    await notifier.loadRecentColdChainLogs();

    final state = container.read(barcodePosProvider);
    expect(state.recentColdChainLogs, isNotNull);
  });

  group('Self-Checkout Barcode Batch Cart Mode', () {
    test(
      'toggleBatchMode and scanUpcBarcode auto-queues matched SKUs',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final notifier = container.read(barcodePosProvider.notifier);
        notifier.toggleBatchMode(true);
        expect(container.read(barcodePosProvider).isBatchModeEnabled, isTrue);

        await notifier.scanUpcBarcode();

        final state = container.read(barcodePosProvider);
        expect(state.batchQueue.length, 1);
        expect(state.batchTotalUnits, 1);
        expect(state.batchSubtotalUsd, greaterThan(0));

        final persisted = await sl<BatchScanRepository>().getQueueItems();
        expect(persisted.length, 1);
      },
    );

    test(
      'submitManualUpc validates format and handles catalog match',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final notifier = container.read(barcodePosProvider.notifier);
        notifier.toggleBatchMode(true);

        // Empty UPC triggers inline error
        final emptyOk = await notifier.submitManualUpc('   ');
        expect(emptyOk, isFalse);
        expect(container.read(barcodePosProvider).manualUpcError, isNotNull);

        // Invalid short UPC triggers format validation error
        final invalidOk = await notifier.submitManualUpc('12AB');
        expect(invalidOk, isFalse);
        expect(
          container.read(barcodePosProvider).manualUpcError,
          contains('8 to 14'),
        );

        // Unmatched numeric UPC reports not found
        final missingOk = await notifier.submitManualUpc('999999999999');
        expect(missingOk, isFalse);
        expect(
          container.read(barcodePosProvider).manualUpcError,
          contains('No catalog SKU found'),
        );

        // Valid catalog UPC clears error and queues SKU
        final validUpc = SeededCatalog.initialProducts.first.upcBarcode;
        final validOk = await notifier.submitManualUpc(validUpc);
        expect(validOk, isTrue);

        final state = container.read(barcodePosProvider);
        expect(state.manualUpcError, isNull);
        expect(state.batchDistinctSkus, 1);
        expect(state.batchTotalUnits, 1);
      },
    );

    test(
      'increment, decrement, remove, and clear manage batch queue cleanly',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final notifier = container.read(barcodePosProvider.notifier);
        final p1 = SeededCatalog.initialProducts[0];
        final p2 = SeededCatalog.initialProducts[1];

        await notifier.enqueueProductToBatch(p1);
        await notifier.enqueueProductToBatch(p1); // should increment to 2
        await notifier.enqueueProductToBatch(p2);

        var state = container.read(barcodePosProvider);
        expect(state.batchDistinctSkus, 2);
        expect(state.batchTotalUnits, 3);

        final p1Item = state.batchQueue.firstWhere(
          (i) => i.product.id == p1.id,
        );
        await notifier.incrementBatchItem(p1Item.id);
        expect(container.read(barcodePosProvider).batchTotalUnits, 4);

        await notifier.decrementBatchItem(p1Item.id);
        expect(container.read(barcodePosProvider).batchTotalUnits, 3);

        await notifier.removeBatchItem(p1Item.id);
        state = container.read(barcodePosProvider);
        expect(state.batchDistinctSkus, 1);
        expect(state.batchTotalUnits, 1);

        await notifier.clearBatchQueue();
        expect(container.read(barcodePosProvider).batchQueue, isEmpty);
      },
    );

    test(
      'commitBatchToCart moves queued items to cartProvider and clears queue',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final posNotifier = container.read(barcodePosProvider.notifier);
        final cartNotifier = container.read(cartProvider.notifier);

        final p1 = SeededCatalog.initialProducts[0];
        final p2 = SeededCatalog.initialProducts[1];
        await posNotifier.enqueueProductToBatch(p1, quantity: 2);
        await posNotifier.enqueueProductToBatch(p2, quantity: 1);

        final committed = await posNotifier.commitBatchToCart(
          (product, {int quantity = 1}) =>
              cartNotifier.addToCart(product, quantity: quantity),
        );

        expect(committed, 3);
        expect(container.read(barcodePosProvider).batchQueue, isEmpty);
        expect(container.read(barcodePosProvider).isCommittingBatch, isFalse);
        expect(container.read(cartProvider).totalItemCount, 3);

        final persistedQueue = await sl<BatchScanRepository>().getQueueItems();
        expect(persistedQueue, isEmpty);
      },
    );
  });
}
