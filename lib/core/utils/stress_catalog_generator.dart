import '../../domain/entities/product.dart';
import '../constants/seeded_catalog.dart';

/// Deterministically synthesizes enterprise-scale catalog SKUs for stress tests.
class StressCatalogGenerator {
  static const String stressIdPrefix = 'stress_sku_';
  static const int defaultStressSkuCount = 500;

  static const List<String> _editionLabels = [
    'Enterprise',
    'Pro',
    'Ultra',
    'Compact',
    'Studio',
    'Field',
    'Prime',
    'Max',
    'Series X',
    'Refurbished',
  ];

  static const List<String> _zones = [
    'Hub A1',
    'Hub B2',
    'Hub C3',
    'Cold-Zone',
    'Vault',
  ];

  /// Generates [count] unique [Product] records derived from [SeededCatalog].
  ///
  /// Every generated item has a unique `id` prefixed with [stressIdPrefix] so
  /// stress records can be inserted and purged without touching base catalog SKUs.
  static List<Product> generate({int count = defaultStressSkuCount}) {
    if (count < 1) {
      throw ArgumentError.value(count, 'count', 'Must be at least 1.');
    }

    final templates = SeededCatalog.initialProducts;
    final generated = <Product>[];

    for (var i = 0; i < count; i++) {
      final seq = i + 1;
      final template = templates[i % templates.length];
      final edition =
          _editionLabels[(i ~/ templates.length) % _editionLabels.length];
      final zone = _zones[i % _zones.length];
      final aisle = (i % 12) + 1;
      final bay = String.fromCharCode(65 + (i % 6));
      final rack = (i % 9) + 1;

      final priceFactor = 0.75 + ((i % 11) * 0.06);
      final priceUsd = double.parse(
        (template.priceUsd * priceFactor).toStringAsFixed(2),
      );
      final originalPriceUsd = double.parse(
        (priceUsd * 1.18).toStringAsFixed(2),
      );
      final competitorPriceUsd = double.parse(
        (priceUsd * 1.09).toStringAsFixed(2),
      );
      final rating = double.parse(
        (3.8 + ((i % 13) * 0.1)).clamp(3.8, 5.0).toStringAsFixed(1),
      );
      final stock = 4 + ((i * 7) % 140);
      final paddedSeq = seq.toString().padLeft(4, '0');
      final upcSuffix = seq.toString().padLeft(7, '0');

      generated.add(
        template.copyWith(
          id: '$stressIdPrefix$paddedSeq',
          name: '${template.name} $edition #$paddedSeq',
          priceUsd: priceUsd,
          originalPriceUsd: originalPriceUsd,
          competitorPriceUsd: competitorPriceUsd,
          rating: rating,
          reviewCount: 15 + ((i * 19) % 850),
          isFlashSale: i % 4 == 0,
          isExpressDelivery: i % 3 != 0,
          darkStoreStock: stock,
          aisleLocation: 'Aisle $aisle, Bay $bay$rack ($zone)',
          upcBarcode: '08945$upcSuffix',
          isWishlisted: false,
        ),
      );
    }

    return generated;
  }

  /// Returns true when [productId] was synthesized by [StressCatalogGenerator].
  static bool isStressSkuId(String productId) =>
      productId.startsWith(stressIdPrefix);
}
