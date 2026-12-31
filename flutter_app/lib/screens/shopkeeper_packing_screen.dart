import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';

/// Screen 14 — Packing & Delivery Queue
/// Includes mid-packing "Report Out of Stock" with optional substitute & auto stock-off.
class ShopkeeperPackingScreen extends StatelessWidget {
  const ShopkeeperPackingScreen({super.key, required this.repo});

  final PurchoonyRepository repo;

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
                  style: const TextStyle(fontSize: 13.5, color: PurchoonyColors.inkMuted),
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: markStockOff,
                  activeColor: PurchoonyColors.brandGreen,
                  title: const Text('Also turn OFF in My Shop Stock', style: TextStyle(fontSize: 13.5)),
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
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                repo.reportMissingDuringPacking(
                  orderId: order.id,
                  orderItemId: item.id,
                  markOutOfStockInShop: markStockOff,
                  substituteName: subNameCtrl.text.trim().isEmpty ? null : subNameCtrl.text.trim(),
                  substitutePrice: double.tryParse(subPriceCtrl.text.trim()),
                );
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Customer notified of out-of-stock item.')),
                );
              },
              style: ElevatedButton.styleFrom(backgroundColor: PurchoonyColors.warningInk),
              child: const Text('Notify Customer'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        final shop = repo.activeShop;
        final packing = repo.orders
            .where((o) => o.shopId == shop.id && o.status == OrderStatus.packing)
            .toList();
        final outForDelivery = repo.orders
            .where((o) => o.shopId == shop.id && o.status == OrderStatus.outForDelivery)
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
            Text('Packing (${packing.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            ...packing.map((order) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '#${order.orderCode} · ${order.customerName} · Collect ${formatRupees(order.adjustedTotal)} Cash',
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(order.deliveryAddress, style: const TextStyle(fontSize: 13, color: PurchoonyColors.inkMuted)),
                          const Divider(height: 20),
                          ...order.items
                              .where((i) => i.availability != ItemAvailability.missing)
                              .map((item) => Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${item.productName} ${item.packSize} (x${item.quantity})',
                                            style: const TextStyle(fontSize: 13.5),
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () => _showOutOfStockDialog(context, order, item),
                                          child: const Text(
                                            'Out of stock?',
                                            style: TextStyle(fontSize: 12.5, color: PurchoonyColors.warningInk),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: () => repo.markOutForDelivery(order.id),
                              child: const Text('Mark Out for Delivery'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )),
            const SizedBox(height: 16),
            Text('Out for Delivery (${outForDelivery.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            ...outForDelivery.map((order) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '#${order.orderCode} · ${order.customerName} · Collect ${formatRupees(order.adjustedTotal)} Cash',
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(order.deliveryAddress, style: const TextStyle(fontSize: 13, color: PurchoonyColors.inkMuted)),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => callPhoneNumber(context, order.customerPhone),
                                  icon: const Icon(Icons.call_outlined, size: 18),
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
