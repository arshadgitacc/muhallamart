import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'order_tracking_screen.dart';

/// Screen 05 — Order Placed Confirmation
/// Plays a system sound + gentle vibration once when the order is placed.
class OrderPlacedScreen extends StatefulWidget {
  const OrderPlacedScreen({
    super.key,
    required this.repo,
    required this.order,
  });

  final PurchoonyRepository repo;
  final PurchoonyOrder order;

  @override
  State<OrderPlacedScreen> createState() => _OrderPlacedScreenState();
}

class _OrderPlacedScreenState extends State<OrderPlacedScreen> {
  @override
  void initState() {
    super.initState();
    // Play confirmation sound + haptic once when screen opens (zero extra packages).
    SystemSound.play(SystemSoundType.alert);
    HapticFeedback.mediumImpact();
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final repo = widget.repo;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Text(
                'Purchoony',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: PurchoonyColors.brandGreen,
                ),
              ),
              const Spacer(),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const CircleAvatar(
                        radius: 28,
                        backgroundColor: PurchoonyColors.brandGreen,
                        child: Icon(Icons.check, color: Colors.white, size: 32),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Order Sent to Shop!',
                        style: TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Order #${order.orderCode} · ${order.shopName}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 13.5, color: PurchoonyColors.inkMuted),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: PurchoonyColors.warningBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: PurchoonyColors.warningBorder
                                .withValues(alpha: 0.4),
                          ),
                        ),
                        child: const Text(
                          'Waiting for shopkeeper to verify stock availability. You will be notified if any item is missing.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 13, color: PurchoonyColors.warningInk),
                        ),
                      ),
                      const SizedBox(height: 18),
                      _SummaryRow(
                          'Items requested', '${order.items.length} items'),
                      const Divider(height: 18),
                      const _SummaryRow('Payment method', 'Cash on Delivery'),
                      const Divider(height: 18),
                      _SummaryRow(
                        'Estimated Cash Total',
                        formatRupees(order.originalTotal),
                        bold: true,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'No payment taken now. Pay cash when your order arrives.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12, color: PurchoonyColors.inkMuted),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                        builder: (_) =>
                            OrderTrackingScreen(repo: repo, orderId: order.id),
                      ),
                    );
                  },
                  child: const Text('Track Order Status'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton(
                  onPressed: () =>
                      Navigator.of(context).popUntil((r) => r.isFirst),
                  child: const Text('Back to Nearby Shops'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 14,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      color: PurchoonyColors.ink,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: style),
        Text(value, style: style),
      ],
    );
  }
}
