import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omni_cart_app/core/constants/app_constants.dart';
import 'package:omni_cart_app/core/constants/seeded_catalog.dart';
import 'package:omni_cart_app/core/network/mock_network_interceptor.dart';
import 'package:omni_cart_app/core/services/enterprise_stress_runner.dart';
import 'package:omni_cart_app/core/utils/stress_catalog_generator.dart';
import 'package:omni_cart_app/data/datasources/local_database.dart';
import 'package:omni_cart_app/data/repositories/batch_scan_repository_impl.dart';
import 'package:omni_cart_app/data/repositories/catalog_repository_impl.dart';
import 'package:omni_cart_app/presentation/catalog/notifiers/catalog_notifier.dart';
import 'package:omni_cart_app/presentation/settings/stress_test_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/mock_repositories.dart';

Future<Database> _openInMemoryDb() async {
  return databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE products (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            description TEXT NOT NULL,
            brand TEXT NOT NULL,
            category TEXT NOT NULL,
            price_usd REAL NOT NULL,
            original_price_usd REAL NOT NULL,
            rating REAL NOT NULL,
            review_count INTEGER NOT NULL,
            is_flash_sale INTEGER NOT NULL,
            is_express INTEGER NOT NULL,
            dark_store_stock INTEGER NOT NULL,
            aisle_location TEXT NOT NULL,
            upc_barcode TEXT NOT NULL,
            competitor_price_usd REAL NOT NULL,
            competitor_name TEXT NOT NULL,
            available_colors TEXT NOT NULL,
            available_sizes TEXT NOT NULL,
            selected_color TEXT NOT NULL,
            selected_size TEXT NOT NULL,
            specs_json TEXT NOT NULL,
            image_asset TEXT NOT NULL,
            is_wishlisted INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE reviews (
            id TEXT PRIMARY KEY,
            product_id TEXT NOT NULL,
            author_name TEXT NOT NULL,
            rating REAL NOT NULL,
            date TEXT NOT NULL,
            comment TEXT NOT NULL,
            is_verified INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute('''
          CREATE TABLE addresses (
            id TEXT PRIMARY KEY,
            full_name TEXT NOT NULL,
            street_address TEXT NOT NULL,
            city TEXT NOT NULL,
            postal_code TEXT NOT NULL,
            phone_number TEXT NOT NULL,
            is_default INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE exchange_rates (
            code TEXT PRIMARY KEY,
            symbol TEXT NOT NULL,
            rate_to_usd REAL NOT NULL,
            last_updated INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE batch_scan_queue (
            id TEXT PRIMARY KEY,
            product_id TEXT NOT NULL,
            scanned_barcode TEXT NOT NULL,
            quantity INTEGER NOT NULL,
            scanned_at INTEGER NOT NULL
          )
        ''');
      },
    ),
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() {
    registerMockServices();
  });

  group('StressCatalogGenerator', () {
    test('generates 525 unique SKUs across categories with valid UPCs', () {
      final skus = StressCatalogGenerator.generate(count: 525);
      expect(skus.length, 525);

      final ids = skus.map((p) => p.id).toSet();
      final upcs = skus.map((p) => p.upcBarcode).toSet();
      final categories = skus.map((p) => p.category).toSet();

      expect(ids.length, 525);
      expect(upcs.length, 525);
      expect(categories.length, 5);
      expect(
        skus.every((p) => StressCatalogGenerator.isStressSkuId(p.id)),
        isTrue,
      );
      expect(skus.every((p) => p.upcBarcode.length == 12), isTrue);
      expect(skus.every((p) => p.priceUsd > 0 && p.darkStoreStock > 0), isTrue);
    });

    test('rejects invalid non-positive SKU counts', () {
      expect(
        () => StressCatalogGenerator.generate(count: 0),
        throwsArgumentError,
      );
      expect(
        () => StressCatalogGenerator.generate(count: -5),
        throwsArgumentError,
      );
    });
  });

  group('MockNetworkInterceptor Offline & Packet Drop Simulation', () {
    test('rejects requests when synthetic offline drop is enabled', () async {
      SharedPreferences.setMockInitialValues({
        AppConstants.prefSimulatedLatency: 0,
        AppConstants.prefSimulateOfflineDrop: true,
      });

      final dio = createMockDio(
        AppDatabase.instance,
        productsLoader: () async => SeededCatalog.initialProducts,
      );

      await expectLater(
        dio.get('/api/stress/catalog'),
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.connectionError,
          ),
        ),
      );
    });

    test(
      'triggers deterministic packet drops at configured drop rate',
      () async {
        SharedPreferences.setMockInitialValues({
          AppConstants.prefSimulatedLatency: 0,
          AppConstants.prefSimulateOfflineDrop: false,
          AppConstants.prefPacketDropRate: 100,
        });

        final dio = createMockDio(
          AppDatabase.instance,
          random: Random(42),
          productsLoader: () async => SeededCatalog.initialProducts,
        );

        await expectLater(
          dio.get('/api/catalog'),
          throwsA(
            isA<DioException>().having(
              (e) => e.type,
              'type',
              DioExceptionType.connectionTimeout,
            ),
          ),
        );
      },
    );

    test(
      'serves 500+ SKU stress catalog payload when network is healthy',
      () async {
        SharedPreferences.setMockInitialValues({
          AppConstants.prefSimulatedLatency: 0,
          AppConstants.prefSimulateOfflineDrop: false,
          AppConstants.prefPacketDropRate: 0,
        });

        final skus = StressCatalogGenerator.generate(count: 510);
        final dio = createMockDio(
          AppDatabase.instance,
          productsLoader: () async => skus,
        );

        final response = await dio.get('/api/stress/catalog');
        expect(response.statusCode, 200);
        final body = response.data as Map<String, dynamic>;
        expect(body['count'], 510);
      },
    );
  });

  group('End-to-End SQLite 500+ SKU Stress & Recovery', () {
    late Database db;

    setUp(() async {
      db = await _openInMemoryDb();
      AppDatabase.instance.setDatabaseForTesting(db);
      await AppDatabase.instance.seedInitialData();
    });

    tearDown(() async {
      await db.close();
    });

    test('runs full 525-SKU stress suite with synthetic network drops and preserves base catalog', () async {
      SharedPreferences.setMockInitialValues({
        AppConstants.prefSimulatedLatency: 120,
        AppConstants.prefSimulateOfflineDrop: false,
        AppConstants.prefPacketDropRate: 0,
      });

      final catalogRepo = CatalogRepositoryImpl(database: AppDatabase.instance);
      final batchRepo = BatchScanRepositoryImpl(database: AppDatabase.instance);
      final dio = createMockDio(AppDatabase.instance, random: Random(7));

      final runner = EnterpriseStressRunner(
        catalogRepository: catalogRepo,
        batchScanRepository: batchRepo,
        dio: dio,
      );

      final report = await runner.runStressSuite(
        skuCount: 525,
        networkProbes: 20,
        dropRatePercent: 40,
        probeLatencyMs: 0,
        cleanupStressSkusAfter: true,
      );

      expect(report.passed, isTrue);
      expect(report.totalCatalogCount, 550);
      expect(report.networkAttempts, 20);
      expect(report.networkDrops, greaterThan(0));
      expect(report.offlineFallbacks, report.networkDrops);
      expect(report.batchQueueUnitsProcessed, greaterThan(0));

      // Base catalog remains intact and stress queue items are cleaned up.
      final remainingProducts = await catalogRepo.getProducts();
      expect(remainingProducts.length, SeededCatalog.initialProducts.length);
      final remainingQueue = await batchRepo.getQueueItems();
      expect(remainingQueue, isEmpty);

      // Prior SharedPreferences simulation flags were restored.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(AppConstants.prefSimulatedLatency), 120);
      expect(prefs.getBool(AppConstants.prefSimulateOfflineDrop), isFalse);
      expect(prefs.getInt(AppConstants.prefPacketDropRate), 0);
    });
  });

  group('StressTestNotifier & Catalog Immutability', () {
    test(
      'injects 500 SKUs, runs suite, resets isRunning, and restores catalog',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final stressNotifier = container.read(stressTestProvider.notifier);
        final injected = await stressNotifier.injectStressSkus(count: 500);
        expect(injected, 500);
        expect(container.read(stressTestProvider).injectedStressSkuCount, 500);

        final catalogNotifier = container.read(catalogProvider.notifier);
        await catalogNotifier.loadCatalog();
        final beforeSortIds = container
            .read(catalogProvider)
            .allProducts
            .map((p) => p.id)
            .toList();
        expect(beforeSortIds.length, 525);

        catalogNotifier.setSort(CatalogSort.priceLowHigh);
        final afterSortAllIds = container
            .read(catalogProvider)
            .allProducts
            .map((p) => p.id)
            .toList();
        expect(afterSortAllIds, beforeSortIds);

        final report = await stressNotifier.runStressSuite(
          skuCount: 500,
          networkProbes: 10,
          dropRatePercent: 50,
        );
        expect(report, isNotNull);
        expect(report!.passed, isTrue);
        expect(container.read(stressTestProvider).isRunning, isFalse);

        final removed = await stressNotifier.restoreStandardCatalog();
        expect(removed, 500);
        expect(container.read(stressTestProvider).injectedStressSkuCount, 0);
      },
    );
  });
}
