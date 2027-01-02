import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../services/scan_feedback.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'barcode_scanner_screen.dart';
import 'shopkeeper_order_detail_screen.dart';

/// Screen 14 — Packing & Delivery Queue
/// Includes barcode scan-to-verify checklist and mid-packing "Report Out of Stock".
class ShopkeeperPackingScreen extends StatefulWidget {
  const ShopkeeperPackingScreen({super.key, required this.repo});

  final PurchoonyRepository repo;

  @override
  State<ShopkeeperPackingScreen> createState() =>
      _ShopkeeperPackingScreenState();
}

class _ShopkeeperPackingScreenState extends State<ShopkeeperPackingScreen> {
  final Set<String> _verifiedItemIds = {};

  String? _resolveBarcode(OrderItem item) {
    if (item.barcode != null && item.barcode!.isNotEmpty) return item.barcode;
    final match =
        widget.repo.masterProducts.where((p) => p.id == item.productId);
    return match.isEmpty ? null : match.first.barcode;
  }

  Future<void> _scanToVerify(PurchoonyOrder order) async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => BarcodeScannerScreen(
          title: 'Verify · ${order.customerName}',
          helperText: 'Scan each packet before sealing the delivery bag.',
        ),
      ),
    );
    if (code == null || code.isEmpty || !mounted) return;

    final matches = order.items.where(
      (i) =>
          i.availability != ItemAvailability.missing &&
          _resolveBarcode(i) == code,
    );
    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                'Barcode $code is not in ${order.customerName}\'s order.')),
      );
      return;
    }

    final item = matches.first;
    final alreadyVerified = _verifiedItemIds.contains(item.id);
    setState(() => _verifiedItemIds.add(item.id));
    if (!alreadyVerified) {
      await playMatchedBarcodeBeep();
      if (!mounted) return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          alreadyVerified
              ? '${item.productName} is already verified.'
              : 'Verified ${item.productName} ×${item.quantity}.',
        ),
      ),
    );
  }

  Future<void> _editLooseWeightDialog(
      PurchoonyOrder order, OrderItem item) async {
    final ctrl = TextEditingController(
      text: (item.finalWeightKg ?? item.quantity.toDouble()).toStringAsFixed(2),
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Final Weight · ${item.productName}'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Final weight (kg)',
            helperText: 'Rate: ${formatRupees(item.unitPrice)}/kg',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final next = double.tryParse(ctrl.text.trim());
              if (next != null && next > 0) {
                widget.repo.setLooseItemWeight(
                  orderId: order.id,
                  orderItemId: item.id,
                  finalWeightKg: next,
                );
              }
              Navigator.pop(ctx);
            },
            child: const Text('Update Total'),
          ),
        ],
      ),
    );
  }

  Future<void> _showOutOfStockDialog(
    BuildContext context,
    PurchoonyOrder order,
    OrderItem item,
  ) async {
    bool markStockOff = true;
    final subNameCtrl = TextEditingController();
    final subPriceCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Out of Stock While Packing'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.productName} ${item.packSize} will be paused and sent back to ${order.customerName} for approval.',
                  style: const TextStyle(
                      fontSize: 13.5, color: PurchoonyColors.inkMuted),
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: markStockOff,
                  activeColor: PurchoonyColors.brandGreen,
                  title: const Text('Also turn OFF in My Shop Stock',
                      style: TextStyle(fontSize: 13.5)),
                  onChanged: (v) => setState(() => markStockOff = v ?? true),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: subNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Optional Substitute Name',
                    hintText: 'e.g. Sunpure Oil 1 L',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: subPriceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Substitute Price (₹)',
                    hintText: '142',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                repo.reportMissingDuringPacking(
                  orderId: order.id,
                  orderItemId: item.id,
                  markOutOfStockInShop: markStockOff,
                  substituteName: subNameCtrl.text.trim().isEmpty
                      ? null
                      : subNameCtrl.text.trim(),
                  substitutePrice: double.tryParse(subPriceCtrl.text.trim()),
                );
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('Customer notified of out-of-stock item.')),
                );
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: PurchoonyColors.warningInk),
              child: const Text('Notify Customer'),
            ),
          ],
        ),
      ),
    );
  }

  PurchoonyRepository get repo => widget.repo;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        final shop = repo.activeShop;
        final packing = repo.orders
            .where(
                (o) => o.shopId == shop.id && o.status == OrderStatus.packing)
            .toList();
        final outForDelivery = repo.orders
            .where((o) =>
                o.shopId == shop.id && o.status == OrderStatus.outForDelivery)
            .toList();

        if (packing.isEmpty && outForDelivery.isEmpty) {
          return const EmptyStateView(
            icon: Icons.local_shipping_outlined,
            title: 'Nothing in packing or delivery',
            subtitle: 'Approved orders appear here ready to bag and deliver.',
          );
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Packing (${packing.length})',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            ...packing.map((order) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${order.customerName} · Collect ${formatRupees(order.adjustedTotal)} ${order.paymentMethod == PaymentMethod.khata ? "Khata" : "Cash"}',
                                  style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () => _scanToVerify(order),
                                icon: const Icon(Icons.qr_code_scanner_rounded,
                                    size: 17),
                                label: const Text('Scan'),
                              ),
                            ],
                          ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(0, 28),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => ShopkeeperOrderDetailScreen(
                                      repo: repo,
                                      orderId: order.id,
                                    ),
                                  ),
                                );
                              },
                              child: const Text('View Details'),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(order.deliveryAddress,
                              style: const TextStyle(
                                  fontSize: 13,
                                  color: PurchoonyColors.inkMuted)),
                          const Divider(height: 20),
                          ...order.items
                              .where((i) =>
                                  i.availability != ItemAvailability.missing)
                              .map((item) {
                            final verified = _verifiedItemIds.contains(item.id);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  ProductThumbnail(
                                    name: item.customerChoice ==
                                                CustomerMissingChoice
                                                    .acceptedSubstitute &&
                                            item.substituteName != null
                                        ? item.substituteName!
                                        : item.productName,
                                    size: 38,
                                    borderRadius: 8,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${item.productName} ${item.packSize} (x${item.quantity})',
                                          style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w500),
                                        ),
                                        Wrap(
                                          spacing: 8,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            if (item.isLooseWeight)
                                              TextButton(
                                                style: TextButton.styleFrom(
                                                  padding: EdgeInsets.zero,
                                                  minimumSize:
                                                      const Size(0, 32),
                                                  tapTargetSize:
                                                      MaterialTapTargetSize
                                                          .shrinkWrap,
                                                ),
                                                onPressed: () =>
                                                    _editLooseWeightDialog(
                                                        order, item),
                                                child: Text(
                                                  'Final: ${(item.finalWeightKg ?? item.quantity.toDouble()).toStringAsFixed(2)} kg',
                                                  style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700),
                                                ),
                                              ),
                                            TextButton(
                                              style: TextButton.styleFrom(
                                                padding: EdgeInsets.zero,
                                                minimumSize: const Size(0, 32),
                                                tapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ),
                                              onPressed: () =>
                                                  _showOutOfStockDialog(
                                                      context, order, item),
                                              child: const Text(
                                                'Out of stock?',
                                                style: TextStyle(
                                                    fontSize: 12,
                                                    color: PurchoonyColors
                                                        .warningInk),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (verified)
                                    const Padding(
                                      padding: EdgeInsets.only(left: 6),
                                      child: Icon(
                                        Icons.check_circle_rounded,
                                        size: 20,
                                        color: PurchoonyColors.brandGreen,
                                      ),
                                    ),
                                ],
                              ),
                            );
                          }),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            initialValue: order.assignedHelper,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Delivery Helper',
                              isDense: true,
                            ),
                            items: repo.deliveryHelpers
                                .map((h) =>
                                    DropdownMenuItem(value: h, child: Text(h)))
                                .toList(),
                            onChanged: (val) {
                              if (val != null)
                                repo.assignDeliveryHelper(order.id, val);
                            },
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              OutlinedButton(
                                onPressed: () async {
                                  final messenger =
                                      ScaffoldMessenger.of(context);
                                  final reason =
                                      await showShopkeeperCancelDialog(
                                    context,
                                    order,
                                  );
                                  if (reason == null || !mounted) return;
                                  repo.cancelOrder(
                                    order.id,
                                    note: 'Cancelled by shopkeeper: $reason',
                                  );
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                          'Order for ${order.customerName} cancelled.'),
                                    ),
                                  );
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFFB91C1C),
                                ),
                                child: const Text('Cancel'),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: () =>
                                      repo.markOutForDelivery(order.id),
                                  child: const Text('Mark Out for Delivery'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                )),
            const SizedBox(height: 16),
            Text('Out for Delivery (${outForDelivery.length})',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            ...outForDelivery.map((order) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${order.customerName} · Collect ${formatRupees(order.adjustedTotal)} ${order.paymentMethod == PaymentMethod.khata ? "Khata" : "Cash"}',
                                  style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700),
                                ),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  minimumSize: const Size(0, 32),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          ShopkeeperOrderDetailScreen(
                                        repo: repo,
                                        orderId: order.id,
                                      ),
                                    ),
                                  );
                                },
                                child: const Text('View Details'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${order.deliveryAddress} · Helper: ${order.assignedHelper} · ${order.cashCollected ? "Cash Settled" : "Cash Pending"}',
                            style: const TextStyle(
                                fontSize: 12.5,
                                color: PurchoonyColors.inkMuted),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => callPhoneNumber(
                                      context, order.customerPhone),
                                  icon:
                                      const Icon(Icons.call_outlined, size: 18),
                                  label: const Text('Call Customer'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: () => repo.markDelivered(order.id),
                                  child: const Text('Mark Delivered'),
                                ),
                              ),
                            ],
                          ),
                          if (order.paymentMethod == PaymentMethod.cod &&
                              !order.cashCollected) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                onPressed: () =>
                                    repo.markHelperCashSettled(order.id),
                                child: const Text('Mark Helper Cash Collected'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                )),
            const SizedBox(height: 6),
            const Text(
              'Once delivered, the customer confirms receipt in their app to close the order.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: PurchoonyColors.inkMuted),
            ),
          ],
        );
      },
    );
  }
}
