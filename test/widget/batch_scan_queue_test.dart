import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omni_cart_app/core/constants/seeded_catalog.dart';
import 'package:omni_cart_app/core/theme/app_theme.dart';
import 'package:omni_cart_app/presentation/barcode_pos/notifiers/barcode_pos_notifier.dart';
import 'package:omni_cart_app/presentation/barcode_pos/views/barcode_pos_view.dart';
import 'package:omni_cart_app/presentation/cart_checkout/notifiers/cart_notifier.dart';

import '../helpers/mock_repositories.dart';

void main() {
  setUp(() {
    registerMockServices();
  });

  testWidgets(
    'BatchScanQueueCard validates manual UPC, increments qty, and commits to cart',
    (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const BarcodePosView(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final element = tester.element(find.byType(BarcodePosView));
      final container = ProviderScope.containerOf(element);

      // Enable Batch Mode switch
      final switchFinder = find.byType(Switch);
      expect(switchFinder, findsOneWidget);
      await tester.ensureVisible(switchFinder);
      await tester.tap(switchFinder);
      await tester.pump();
      expect(container.read(barcodePosProvider).isBatchModeEnabled, isTrue);

      // Invalid UPC shows inline validation error
      final upcField = find.byType(TextField);
      await tester.ensureVisible(upcField);
      await tester.enterText(upcField, '123');
      await tester.tap(find.text('Lookup'));
      await tester.pump();
      expect(find.textContaining('8 to 14'), findsOneWidget);

      // Enter valid catalog UPC and commit to batch
      final sampleProduct = SeededCatalog.initialProducts.first;
      await tester.enterText(upcField, sampleProduct.upcBarcode);
      await tester.tap(find.text('Lookup'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text(sampleProduct.name), findsWidgets);
      expect(find.text('Commit Batch to Cart (1)'), findsOneWidget);

      // Increment queued quantity
      final plusIcon = find.byIcon(Icons.add_circle_outline);
      await tester.ensureVisible(plusIcon);
      await tester.tap(plusIcon);
      await tester.pump();

      expect(find.text('Commit Batch to Cart (2)'), findsOneWidget);

      // Commit batch items to cart
      final commitButton = find.text('Commit Batch to Cart (2)');
      await tester.ensureVisible(commitButton);
      await tester.tap(commitButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(container.read(cartProvider).totalItemCount, 2);
      expect(container.read(barcodePosProvider).batchQueue, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'BarcodePosView with matched SKU and batch queue has zero overflows at 800x360 landscape',
    (tester) async {
      tester.view.physicalSize = const Size(800, 360);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const BarcodePosView(),
          ),
        ),
      );
      await tester.pump();

      final element = tester.element(find.byType(BarcodePosView));
      final container = ProviderScope.containerOf(element);
      final notifier = container.read(barcodePosProvider.notifier);

      notifier.toggleBatchMode(true);
      await notifier.submitManualUpc(
        SeededCatalog.initialProducts[0].upcBarcode,
      );
      await notifier.enqueueProductToBatch(
        SeededCatalog.initialProducts[0],
        quantity: 1,
      );
      await notifier.enqueueProductToBatch(
        SeededCatalog.initialProducts[1],
        quantity: 1,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Commit Batch to Cart (3)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
