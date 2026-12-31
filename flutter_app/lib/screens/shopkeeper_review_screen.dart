import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';

/// Screen 13 — Incoming Order Review (Available / Missing toggles + auto COD total)
class ShopkeeperReviewScreen extends StatefulWidget {
  const ShopkeeperReviewScreen({super.key, required this.repo});

  final PurchoonyRepository repo;

  @override
  State<ShopkeeperReviewScreen> createState() => _ShopkeeperReviewScreenState();
}

class _ShopkeeperReviewScreenState extends State<ShopkeeperReviewScreen> {
  void _toggleItem(OrderItem item, ItemAvailability next) {
    setState(() {
      item.availability = next;
      if (next == ItemAvailability.missing) {
        item.missingStage = MissingStage.review;
      } else {
        item.missingStage = null;
        item.substituteName = null;
        item.substitutePrice = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final shop = widget.repo.activeShop;
        final pending = widget.repo.orders
            .where((o) =>
                o.shopId == shop.id &&
                (o.status == OrderStatus.placed ||
                    o.status == OrderStatus.reviewing ||
                    o.status == OrderStatus.missingItemAlert))
            .toList();

        if (pending.isEmpty) {
          return const EmptyStateView(
            icon: Icons.inbox_outlined,
            title: 'No new orders right now',
            subtitle: 'New Cash on Delivery orders from nearby homes will appear here.',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: pending.length,
          separatorBuilder: (_, __) => const SizedBox(height: 14),
          itemBuilder: (context, idx) {
            final order = pending[idx];
            final awaitingCustomer = order.status == OrderStatus.missingItemAlert;

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Order #${order.orderCode} · ${order.customerName} · ${formatTime(order.placedAt)}',
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      order.deliveryAddress,
                      style: const TextStyle(fontSize: 13, color: PurchoonyColors.inkMuted),
                    ),
                    if (awaitingCustomer) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: PurchoonyColors.warningBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Waiting for customer to approve missing item',
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: PurchoonyColors.warningInk),
                              ),
                            ),
                            TextButton(
                              onPressed: () => callPhoneNumber(context, order.customerPhone),
                              child: const Text('Call'),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const Divider(height: 22),
                    ...order.items.map((item) {
                      final isMissing = item.availability == ItemAvailability.missing;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${item.productName} ${item.packSize} (x${item.quantity})',
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                                  ),
                                  Text(
                                    formatRupees(item.originalLineTotal),
                                    style: const TextStyle(fontSize: 12.5, color: PurchoonyColors.inkMuted),
                                  ),
                                ],
                              ),
                            ),
                            ToggleButtons(
                              borderRadius: BorderRadius.circular(8),
                              constraints: const BoxConstraints(minHeight: 34, minWidth: 68),
                              selectedColor: Colors.white,
                              fillColor: isMissing ? PurchoonyColors.warningBorder : PurchoonyColors.brandGreen,
                              isSelected: [!isMissing, isMissing],
                              onPressed: awaitingCustomer
                                  ? null
                                  : (btnIdx) => _toggleItem(
                                        item,
                                        btnIdx == 0 ? ItemAvailability.available : ItemAvailability.missing,
                                      ),
                              children: const [
                                Text('Available', style: TextStyle(fontSize: 12)),
                                Text('Missing', style: TextStyle(fontSize: 12)),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4F4F5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Original: ${formatRupees(order.originalTotal)} · Adjusted COD Total: ${formatRupees(order.adjustedTotal)} · ${order.missingCount} missing',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (!awaitingCustomer) ...[
                      const SizedBox(height: 12),
                      if (order.missingCount > 0)
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () => widget.repo.shopReviewSubmit(
                              orderId: order.id,
                              sendMissingAlert: true,
                            ),
                            style: ElevatedButton.styleFrom(backgroundColor: PurchoonyColors.warningInk),
                            child: const Text('Notify Customer of Missing Item'),
                          ),
                        )
                      else
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () => widget.repo.shopReviewSubmit(
                              orderId: order.id,
                              sendMissingAlert: false,
                            ),
                            child: const Text('Mark All Ready & Pack'),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
