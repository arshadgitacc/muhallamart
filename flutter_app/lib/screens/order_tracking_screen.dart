import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'order_delivered_screen.dart';
import 'order_receipt_screen.dart';

/// Screen 07 — Live Order Tracking & Missing-Item Alert
class OrderTrackingScreen extends StatelessWidget {
  const OrderTrackingScreen({
    super.key,
    required this.repo,
    required this.orderId,
  });

  final PurchoonyRepository repo;
  final String orderId;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        final order = repo.findOrder(orderId);
        if (order == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Order Status')),
            body: const EmptyStateView(
              icon: Icons.error_outline,
              title: 'Order not found',
              subtitle: 'Please return to My Orders.',
            ),
          );
        }

        final hasAlert = order.status == OrderStatus.missingItemAlert;
        final hasSubstitute =
            order.items.any((i) => i.availability == ItemAvailability.missing && i.substituteName != null);

        final steps = const [
          (OrderStatus.placed, 'Order Placed'),
          (OrderStatus.reviewing, 'Shop Reviewing'),
          (OrderStatus.packing, 'Packing'),
          (OrderStatus.outForDelivery, 'Out for Delivery'),
          (OrderStatus.delivered, 'Delivered'),
        ];

        int currentStepIdx = 0;
        switch (order.status) {
          case OrderStatus.placed:
            currentStepIdx = 0;
          case OrderStatus.reviewing:
          case OrderStatus.missingItemAlert:
            currentStepIdx = 1;
          case OrderStatus.packing:
            currentStepIdx = 2;
          case OrderStatus.outForDelivery:
            currentStepIdx = 3;
          case OrderStatus.delivered:
          case OrderStatus.closed:
            currentStepIdx = 4;
          case OrderStatus.cancelled:
            currentStepIdx = -1;
        }

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Order #${order.orderCode}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text(
                  '${order.shopName} · ${order.paymentMethod.label}',
                  style: const TextStyle(fontSize: 12, color: PurchoonyColors.inkMuted, fontWeight: FontWeight.w400),
                ),
              ],
            ),
            actions: [
              TextButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => OrderReceiptScreen(
                        repo: repo,
                        orderId: order.id,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.receipt_long_outlined, size: 17),
                label: const Text('Receipt'),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
            children: [
              if (hasAlert)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: PurchoonyColors.warningBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: PurchoonyColors.warningBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${order.missingCount} item${order.missingCount > 1 ? 's' : ''} missing from your order',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: PurchoonyColors.warningInk),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Updated COD total: ${formatRupees(order.adjustedTotal)} (was ${formatRupees(order.originalTotal)}).',
                        style: const TextStyle(fontSize: 13.5, color: PurchoonyColors.ink),
                      ),
                      if (hasSubstitute) ...[
                        const SizedBox(height: 6),
                        const Text(
                          'The shopkeeper also suggested a substitute below.',
                          style: TextStyle(fontSize: 13, color: PurchoonyColors.warningInk, fontWeight: FontWeight.w500),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () {
                                repo.customerApproveMissingUpdate(
                                  orderId: order.id,
                                  acceptSubstitutes: hasSubstitute,
                                );
                              },
                              child: Text(hasSubstitute ? 'Accept & Pack' : 'Continue'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => repo.cancelOrder(
                                order.id,
                                note: 'Cancelled by customer after missing-item alert.',
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: PurchoonyColors.ink,
                                side: const BorderSide(color: PurchoonyColors.hairline),
                              ),
                              child: const Text('Cancel Order'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

              // Step Timeline
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Order Progress', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 14),
                      ...List.generate(steps.length, (i) {
                        final done = currentStepIdx >= i && order.status != OrderStatus.cancelled;
                        final isAlertHere = hasAlert && i == 1;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 12,
                                backgroundColor: isAlertHere
                                    ? PurchoonyColors.warningBorder
                                    : (done ? PurchoonyColors.brandGreen : const Color(0xFFE4E4E7)),
                                child: Icon(
                                  isAlertHere ? Icons.priority_high : Icons.check,
                                  size: 14,
                                  color: (done || isAlertHere) ? Colors.white : PurchoonyColors.inkMuted,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                steps[i].$2,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: done ? FontWeight.w700 : FontWeight.w500,
                                  color: done ? PurchoonyColors.ink : PurchoonyColors.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Line Items
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Items', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      ...order.items.map((item) {
                        final missing = item.availability == ItemAvailability.missing;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ProductThumbnail(
                                name: missing &&
                                        item.customerChoice == CustomerMissingChoice.acceptedSubstitute &&
                                        item.substituteName != null
                                    ? item.substituteName!
                                    : item.productName,
                                size: 42,
                                borderRadius: 9,
                                dimmed: missing &&
                                    item.customerChoice != CustomerMissingChoice.acceptedSubstitute,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${item.productName} ${item.packSize} (x${item.quantity})',
                                      style: TextStyle(
                                        fontSize: 14,
                                        decoration: missing ? TextDecoration.lineThrough : null,
                                        color: missing ? PurchoonyColors.inkMuted : PurchoonyColors.ink,
                                      ),
                                    ),
                                    if (missing && item.substituteName != null)
                                      Text(
                                        'Suggested: ${item.substituteName} (${formatRupees(item.substitutePrice ?? 0)})',
                                        style: const TextStyle(fontSize: 12.5, color: PurchoonyColors.brandGreen, fontWeight: FontWeight.w600),
                                      ),
                                  ],
                                ),
                              ),
                              Text(
                                missing ? 'Missing' : formatRupees(item.lineTotal),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: missing ? PurchoonyColors.danger : PurchoonyColors.ink,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Delivery & Bill Details Preview
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Delivery & Bill Details', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Text(
                        order.deliveryAddress,
                        style: const TextStyle(fontSize: 13.5, color: PurchoonyColors.ink),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        order.deliverySlot.label,
                        style: const TextStyle(fontSize: 12.5, color: PurchoonyColors.brandGreen, fontWeight: FontWeight.w600),
                      ),
                      if (order.deliveryNote.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Note: ${order.deliveryNote}',
                          style: const TextStyle(fontSize: 12.5, color: PurchoonyColors.inkMuted),
                        ),
                      ],
                      const SizedBox(height: 10),
                      const Divider(height: 1),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            order.paymentMethod == PaymentMethod.khata
                                ? 'Monthly Khata Total'
                                : 'Cash on Delivery Total',
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            formatRupees(order.adjustedTotal),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: PurchoonyColors.hairline)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Pay ${formatRupees(order.adjustedTotal)} cash to delivery person',
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: order.status == OrderStatus.delivered
                          ? () {
                              Navigator.of(context).pushReplacement(
                                MaterialPageRoute(
                                  builder: (_) => OrderDeliveredScreen(repo: repo, orderId: order.id),
                                ),
                              );
                            }
                          : null,
                      child: const Text('Confirm Received & Close Order'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
