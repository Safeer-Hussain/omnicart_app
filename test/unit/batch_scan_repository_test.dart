import 'package:flutter_test/flutter_test.dart';
import 'package:omni_cart_app/core/constants/seeded_catalog.dart';
import 'package:omni_cart_app/data/datasources/local_database.dart';
import 'package:omni_cart_app/data/repositories/batch_scan_repository_impl.dart';
import 'package:omni_cart_app/domain/entities/batch_scan_item.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  late BatchScanRepositoryImpl repository;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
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
            CREATE TABLE IF NOT EXISTS batch_scan_queue (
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
    AppDatabase.instance.setDatabaseForTesting(db);
    repository = BatchScanRepositoryImpl(database: AppDatabase.instance);
  });

  tearDown(() async {
    await db.close();
  });

  test('BatchScanRepositoryImpl upserts, fetches, removes, and clears SQLite queue', () async {
    final p1 = SeededCatalog.initialProducts[0];
    final p2 = SeededCatalog.initialProducts[1];

    final item1 = BatchScanItem(
      id: 'batch_${p1.id}',
      product: p1,
      scannedBarcode: p1.upcBarcode,
      quantity: 2,
      scannedAtMillis: 1000,
    );
    final item2 = BatchScanItem(
      id: 'batch_${p2.id}',
      product: p2,
      scannedBarcode: p2.upcBarcode,
      quantity: 1,
      scannedAtMillis: 2000,
    );

    await repository.upsertQueueItem(item1);
    await repository.upsertQueueItem(item2);

    var items = await repository.getQueueItems();
    expect(items.length, 2);
    expect(items.first.id, item2.id); // Sorted by scanned_at DESC
    expect(items.last.quantity, 2);

    // Update quantity via upsert
    await repository.upsertQueueItem(
      item1.copyWith(quantity: 5, scannedAtMillis: 3000),
    );
    items = await repository.getQueueItems();
    expect(items.first.id, item1.id);
    expect(items.first.quantity, 5);

    // Remove single item
    await repository.removeQueueItem(item2.id);
    items = await repository.getQueueItems();
    expect(items.length, 1);

    // Clear queue
    await repository.clearQueue();
    items = await repository.getQueueItems();
    expect(items, isEmpty);
  });
}
