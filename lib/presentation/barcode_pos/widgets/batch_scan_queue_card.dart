import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/app_feedback.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../domain/entities/batch_scan_item.dart';
import '../../cart_checkout/notifiers/cart_notifier.dart';
import '../notifiers/barcode_pos_notifier.dart';

/// Displays and controls the Self-Checkout Barcode Batch Cart Mode queue.
class BatchScanQueueCard extends ConsumerStatefulWidget {
  final BarcodePosState posState;
  final AppCurrency currency;

  const BatchScanQueueCard({
    super.key,
    required this.posState,
    required this.currency,
  });

  @override
  ConsumerState<BatchScanQueueCard> createState() => _BatchScanQueueCardState();
}

class _BatchScanQueueCardState extends ConsumerState<BatchScanQueueCard> {
  final TextEditingController _upcController = TextEditingController();

  @override
  void dispose() {
    _upcController.dispose();
    super.dispose();
  }

  Future<void> _handleManualSubmit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final ok = await ref
        .read(barcodePosProvider.notifier)
        .submitManualUpc(_upcController.text);
    if (ok && mounted) {
      _upcController.clear();
    }
  }

  Future<void> _handleCommitToCart() async {
    final notifier = ref.read(barcodePosProvider.notifier);
    final cartNotifier = ref.read(cartProvider.notifier);
    final units = await notifier.commitBatchToCart(
      (product, {int quantity = 1}) =>
          cartNotifier.addToCart(product, quantity: quantity),
    );
    if (units > 0 && mounted) {
      AppFeedback.showSuccess(
        context,
        'Committed $units scanned unit(s) to your cart.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final posState = widget.posState;
    final currency = widget.currency;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: posState.isBatchModeEnabled
              ? colorScheme.primary
              : colorScheme.outlineVariant,
          width: posState.isBatchModeEnabled ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(colorScheme, posState),
          const SizedBox(height: 10),
          _buildManualUpcBar(colorScheme, posState),
          const SizedBox(height: 12),
          if (posState.batchQueue.isEmpty)
            _buildEmptyQueueState(colorScheme, posState)
          else
            _buildQueueItemsList(colorScheme, posState, currency),
        ],
      ),
    );
  }

  Widget _buildHeader(ColorScheme colorScheme, BarcodePosState posState) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: posState.isBatchModeEnabled
                ? colorScheme.primaryContainer
                : colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            Icons.playlist_add_check,
            size: 18,
            color: posState.isBatchModeEnabled
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Self-Checkout Batch Cart Mode',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: colorScheme.onSurface,
                ),
              ),
              Text(
                posState.isBatchModeEnabled
                    ? 'Auto-queuing UPC scans (${posState.batchDistinctSkus} SKUs, ${posState.batchTotalUnits} units)'
                    : 'Enable to queue multiple UPC scans before checkout',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Switch.adaptive(
          value: posState.isBatchModeEnabled,
          onChanged: (value) {
            ref.read(barcodePosProvider.notifier).toggleBatchMode(value);
          },
        ),
      ],
    );
  }

  Widget _buildManualUpcBar(ColorScheme colorScheme, BarcodePosState posState) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            controller: _upcController,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            onChanged: (_) =>
                ref.read(barcodePosProvider.notifier).clearManualUpcError(),
            onSubmitted: (_) => _handleManualSubmit(),
            style: TextStyle(fontSize: 13, color: colorScheme.onSurface),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Enter UPC (e.g. 079452389101)',
              hintStyle: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
              prefixIcon: Icon(
                Icons.qr_code_2,
                size: 18,
                color: colorScheme.primary,
              ),
              errorText: posState.manualUpcError,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: colorScheme.outlineVariant),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 42,
          child: FilledButton.tonal(
            onPressed: posState.isScanning ? null : _handleManualSubmit,
            child: const Text('Lookup', style: TextStyle(fontSize: 12)),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyQueueState(
    ColorScheme colorScheme,
    BarcodePosState posState,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(
            Icons.fast_forward_outlined,
            size: 18,
            color: colorScheme.secondary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              posState.isBatchModeEnabled
                  ? 'Queue empty. Tap Scan Next to Batch or enter a UPC code to bust the checkout line.'
                  : 'Queue empty. Turn on Batch Mode or tap Add to Batch on a scanned SKU.',
              style: TextStyle(
                fontSize: 11,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQueueItemsList(
    ColorScheme colorScheme,
    BarcodePosState posState,
    AppCurrency currency,
  ) {
    final formattedSubtotal = CurrencyFormatter.format(
      posState.batchSubtotalUsd,
      currency,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...posState.batchQueue.map(
          (item) => _buildQueueItemRow(colorScheme, item, currency),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Batch Total (${posState.batchTotalUnits} units)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formattedSubtotal,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            OutlinedButton(
              onPressed: posState.isCommittingBatch
                  ? null
                  : () {
                      ref.read(barcodePosProvider.notifier).clearBatchQueue();
                      AppFeedback.showInfo(
                        context,
                        'Self-checkout batch queue cleared.',
                      );
                    },
              child: const Text('Clear', style: TextStyle(fontSize: 12)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: posState.isCommittingBatch
                    ? null
                    : _handleCommitToCart,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (posState.isCommittingBatch)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      const Icon(Icons.shopping_cart_checkout, size: 16),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Commit Batch to Cart (${posState.batchTotalUnits})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQueueItemRow(
    ColorScheme colorScheme,
    BatchScanItem item,
    AppCurrency currency,
  ) {
    final lineTotal = CurrencyFormatter.format(item.lineTotalUsd, currency);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                Text(
                  'UPC ${item.scannedBarcode} | $lineTotal',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
            tooltip: 'Decrease Quantity',
            onPressed: () {
              ref.read(barcodePosProvider.notifier).decrementBatchItem(item.id);
            },
            icon: Icon(
              Icons.remove_circle_outline,
              size: 18,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '${item.quantity}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: colorScheme.onSurface,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
            tooltip: 'Increase Quantity',
            onPressed: () {
              ref.read(barcodePosProvider.notifier).incrementBatchItem(item.id);
            },
            icon: Icon(
              Icons.add_circle_outline,
              size: 18,
              color: colorScheme.primary,
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
            tooltip: 'Remove from Batch',
            onPressed: () {
              ref.read(barcodePosProvider.notifier).removeBatchItem(item.id);
            },
            icon: Icon(
              Icons.delete_outline,
              size: 18,
              color: colorScheme.error,
            ),
          ),
        ],
      ),
    );
  }
}
