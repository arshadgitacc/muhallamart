import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'order_receipt_screen.dart';
import 'report_issue_screen.dart';

/// Screen 08 — Order Delivered & Customer Close Confirmation
class OrderDeliveredScreen extends StatefulWidget {
  const OrderDeliveredScreen({
    super.key,
    required this.repo,
    required this.orderId,
  });

  final PurchoonyRepository repo;
  final String orderId;

  @override
  State<OrderDeliveredScreen> createState() => _OrderDeliveredScreenState();
}

class _OrderDeliveredScreenState extends State<OrderDeliveredScreen> {
  int _rating = 5;

  @override
  Widget build(BuildContext context) {
    final order = widget.repo.findOrder(widget.orderId);
    if (order == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Delivered')),
        body: const EmptyStateView(
          icon: Icons.error_outline,
          title: 'Order not found',
          subtitle: 'Return to My Orders.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Order #${order.orderCode}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            Text(
              '${order.shopName} · Delivered',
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
                    repo: widget.repo,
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
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const CircleAvatar(
                    radius: 26,
                    backgroundColor: PurchoonyColors.brandGreen,
                    child: Icon(Icons.check, color: Colors.white, size: 30),
                  ),
                  const SizedBox(height: 12),
                  const Text('Order Delivered', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  const Text(
                    'Please verify your items and pay the delivery person.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13.5, color: PurchoonyColors.inkMuted),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F4F5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Cash Paid on Delivery', style: TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                          formatRupees(order.adjustedTotal),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Items Delivered', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: order.items.map((item) {
                  final removed = item.availability == ItemAvailability.missing &&
                      item.customerChoice != CustomerMissingChoice.acceptedSubstitute;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        ProductThumbnail(
                          name: item.availability == ItemAvailability.missing &&
                                  item.customerChoice == CustomerMissingChoice.acceptedSubstitute &&
                                  item.substituteName != null
                              ? item.substituteName!
                              : item.productName,
                          size: 40,
                          borderRadius: 8,
                          dimmed: removed,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            removed
                                ? '${item.productName} ${item.packSize} — Removed'
                                : '${item.productName} ${item.packSize} (x${item.quantity})',
                            style: TextStyle(
                              fontSize: 14,
                              decoration: removed ? TextDecoration.lineThrough : null,
                              color: removed ? PurchoonyColors.inkMuted : PurchoonyColors.ink,
                            ),
                          ),
                        ),
                        Text(
                          removed ? '₹0' : formatRupees(item.lineTotal),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Rate this order',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (i) {
                      final star = i + 1;
                      return IconButton(
                        onPressed: () => setState(() => _rating = star),
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 40,
                        ),
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          star <= _rating ? Icons.star_rounded : Icons.star_outline_rounded,
                          color: PurchoonyColors.brandGreen,
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () {
                    widget.repo.customerCloseOrder(order.id, rating: _rating);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Order closed. Thank you!')),
                    );
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  },
                  child: const Text('Confirm Received & Close Order'),
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ReportIssueScreen(repo: widget.repo, order: order),
                    ),
                  );
                },
                child: const Text(
                  'Report a missing or wrong item',
                  style: TextStyle(color: PurchoonyColors.brandGreen, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
