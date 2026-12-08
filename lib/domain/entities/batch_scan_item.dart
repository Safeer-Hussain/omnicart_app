import 'product.dart';

/// Represents a queued product item scanned during self-checkout batch mode.
class BatchScanItem {
  final String id;
  final Product product;
  final String scannedBarcode;
  final int quantity;
  final int scannedAtMillis;

  const BatchScanItem({
    required this.id,
    required this.product,
    required this.scannedBarcode,
    required this.quantity,
    required this.scannedAtMillis,
  });

  double get lineTotalUsd => product.priceUsd * quantity;

  BatchScanItem copyWith({
    String? id,
    Product? product,
    String? scannedBarcode,
    int? quantity,
    int? scannedAtMillis,
  }) {
    return BatchScanItem(
      id: id ?? this.id,
      product: product ?? this.product,
      scannedBarcode: scannedBarcode ?? this.scannedBarcode,
      quantity: quantity ?? this.quantity,
      scannedAtMillis: scannedAtMillis ?? this.scannedAtMillis,
    );
  }

  Map<String, dynamic> toDbMap() {
    return {
      'id': id,
      'product_id': product.id,
      'scanned_barcode': scannedBarcode,
      'quantity': quantity,
      'scanned_at': scannedAtMillis,
    };
  }
}
