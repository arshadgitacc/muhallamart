import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'order_delivered_screen.dart';
import 'report_issue_screen.dart';
import 'shop_catalog_screen.dart';

/// Unified Canonical Order Information Screen (Receipt, Tracking & Status Details).
/// Opening from My Orders, View Receipt, or Track Order all routes here.
class OrderReceiptScreen extends StatefulWidget {
  const OrderReceiptScreen({
    super.key,
    required this.repo,
    required this.orderId,
    this.initialShowTracking = false,
  });

  final PurchoonyRepository repo;
  final String orderId;
  final bool initialShowTracking;

  @override
  State<OrderReceiptScreen> createState() => _OrderReceiptScreenState();
}

class _OrderReceiptScreenState extends State<OrderReceiptScreen> {
  late bool _showTracking;

  @override
  void initState() {
    super.initState();
    _showTracking = widget.initialShowTracking;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final repo = widget.repo;
        final order = repo.findOrder(widget.orderId);
        if (order == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Order Details')),
            body: const EmptyStateView(
              icon: Icons.receipt_long_outlined,
              title: 'Order not found',
              subtitle: 'Please return to My Orders.',
            ),
          );
        }

        final billDelta = order.adjustedTotal - order.originalTotal;
        final isClosed = order.status == OrderStatus.closed;
        final canReportIssue =
            order.status == OrderStatus.delivered || isClosed;

        // Determine tracking timeline steps
        final steps = <(OrderStatus, String, bool)>[
          (OrderStatus.placed, 'Order Placed', true),
          (
            OrderStatus.reviewing,
            'Shop Verified Availability',
            order.status != OrderStatus.placed
          ),
          (
            OrderStatus.packing,
            'Items Packed by Shop',
            order.status == OrderStatus.packing ||
                order.status == OrderStatus.outForDelivery ||
                order.status == OrderStatus.delivered ||
                order.status == OrderStatus.closed
          ),
          (
            OrderStatus.outForDelivery,
            'Out for Delivery',
            order.status == OrderStatus.outForDelivery ||
                order.status == OrderStatus.delivered ||
                order.status == OrderStatus.closed
          ),
          (
            OrderStatus.delivered,
            'Delivered to Customer',
            order.status == OrderStatus.delivered ||
                order.status == OrderStatus.closed
          ),
        ];

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Order · #${order.orderCode}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  order.shopName,
                  style: const TextStyle(
                    fontSize: 12,
                    color: PurchoonyColors.inkMuted,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
            actions: [
              if (order.status.isActive)
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _showTracking = !_showTracking;
                    });
                  },
                  icon: Icon(
                    _showTracking
                        ? Icons.receipt_long
                        : Icons.local_shipping_outlined,
                    size: 16,
                    color: PurchoonyColors.brandGreen,
                  ),
                  label: Text(
                    _showTracking ? 'Receipt' : 'Track',
                    style: const TextStyle(
                      color: PurchoonyColors.brandGreen,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 130),
            children: [
              // Order Summary Header Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          StatusLabelText(status: order.status),
                          Text(
                            order.paymentMethod.label,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: PurchoonyColors.inkMuted,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        order.shopName,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: PurchoonyColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Order #${order.orderCode} · Placed ${formatDateTime(order.placedAt)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: PurchoonyColors.inkMuted,
                        ),
                      ),
                      if (order.deliveredAt != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Delivered ${formatDateTime(order.deliveredAt!)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: PurchoonyColors.inkMuted,
                          ),
                        ),
                      ],
                      if (order.closedAt != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Closed & Settled ${formatDateTime(order.closedAt!)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: PurchoonyColors.inkMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Tracking Section (Collapsible or Brought into Focus)
              if (_showTracking && order.status.isActive) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Live Order Tracking',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 14),
                        ...List.generate(steps.length, (i) {
                          final done = steps[i].$3;
                          final isCurrent = order.status.isActive &&
                              done &&
                              (i == steps.length - 1 || !steps[i + 1].$3);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              children: [
                                Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: done
                                        ? PurchoonyColors.brandGreen
                                        : const Color(0xFFE4E4E7),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    isCurrent
                                        ? Icons.radio_button_checked
                                        : Icons.check,
                                    size: 14,
                                    color: done
                                        ? Colors.white
                                        : PurchoonyColors.inkMuted,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  steps[i].$2,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: done
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: done
                                        ? PurchoonyColors.ink
                                        : PurchoonyColors.inkMuted,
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
              ],

              const SizedBox(height: 14),

              // Line Items Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Items Ordered',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 12),
                      ...order.items.map((item) {
                        final missing =
                            item.availability == ItemAvailability.missing;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ProductThumbnail(
                                name: missing &&
                                        item.customerChoice ==
                                            CustomerMissingChoice
                                                .acceptedSubstitute &&
                                        item.substituteName != null
                                    ? item.substituteName!
                                    : item.productName,
                                size: 42,
                                borderRadius: 9,
                                dimmed: missing &&
                                    item.customerChoice !=
                                        CustomerMissingChoice
                                            .acceptedSubstitute,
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
                                        decoration: missing
                                            ? TextDecoration.lineThrough
                                            : null,
                                        color: missing
                                            ? PurchoonyColors.inkMuted
                                            : PurchoonyColors.ink,
                                      ),
                                    ),
                                    if (missing &&
                                        item.substituteName != null) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        'Substitute: ${item.substituteName} (${formatRupees(item.substitutePrice ?? 0)})',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: PurchoonyColors.brandGreen,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Text(
                                missing
                                    ? 'Missing'
                                    : formatRupees(item.lineTotal),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: missing
                                      ? PurchoonyColors.danger
                                      : PurchoonyColors.ink,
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

              // Bill Breakdown & Payment
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Bill & Payment Breakdown',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 12),
                      _ReceiptRow(
                        label: 'Original Items Total',
                        value: formatRupees(order.originalTotal),
                      ),
                      if (billDelta != 0) ...[
                        const SizedBox(height: 6),
                        _ReceiptRow(
                          label: 'Missing Items Deduction',
                          value: formatRupees(billDelta),
                          valueColor: PurchoonyColors.danger,
                        ),
                      ],
                      const SizedBox(height: 6),
                      const _ReceiptRow(
                        label: 'Delivery Charge',
                        value: 'FREE',
                        valueColor: PurchoonyColors.brandGreen,
                      ),
                      const SizedBox(height: 10),
                      const Divider(height: 1),
                      const SizedBox(height: 10),
                      _ReceiptRow(
                        label: order.paymentMethod == PaymentMethod.khata
                            ? 'Monthly Khata Total'
                            : 'Cash on Delivery Total',
                        value: formatRupees(order.adjustedTotal),
                        emphasize: true,
                        valueColor: PurchoonyColors.brandGreen,
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Delivery & Notes Details
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Delivery & Address',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      _DetailLine(
                        icon: Icons.location_on_outlined,
                        text: order.deliveryAddress,
                      ),
                      const SizedBox(height: 8),
                      _DetailLine(
                        icon: Icons.access_time_rounded,
                        text: 'Slot: ${order.deliverySlot.label}',
                      ),
                      if (order.deliveryNote.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _DetailLine(
                          icon: Icons.notes_rounded,
                          text: 'Delivery note: ${order.deliveryNote}',
                        ),
                      ],
                      if (order.voiceOrListNote.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _DetailLine(
                          icon: Icons.mic_rounded,
                          text: 'List note: ${order.voiceOrListNote}',
                        ),
                      ],
                      const SizedBox(height: 8),
                      _DetailLine(
                        icon: Icons.payments_outlined,
                        text: 'Payment mode: ${order.paymentMethod.label}',
                      ),
                    ],
                  ),
                ),
              ),

              // Order Activity History
              if (order.logs.isNotEmpty) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Order Timeline & Status History',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ...order.logs.map((log) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    margin: const EdgeInsets.only(top: 5),
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: log.status ==
                                              OrderStatus.missingItemAlert
                                          ? PurchoonyColors.warningBorder
                                          : PurchoonyColors.brandGreen,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          log.status.label,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: PurchoonyColors.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          log.note,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: PurchoonyColors.inkMuted,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          formatDateTime(log.timestamp),
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: PurchoonyColors.inkSubtle,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            )),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Colors.white,
                border:
                    Border(top: BorderSide(color: PurchoonyColors.hairline)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        final match =
                            repo.shops.where((s) => s.id == order.shopId);
                        if (match.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content:
                                  Text('This shop is currently unavailable.'),
                            ),
                          );
                          return;
                        }
                        repo.reorderToCart(order);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ShopCatalogScreen(
                              repo: repo,
                              shop: match.first,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.replay_rounded, size: 18),
                      label: const Text('Reorder These Items'),
                    ),
                  ),
                  if (order.status == OrderStatus.delivered) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => OrderDeliveredScreen(
                                  repo: repo, orderId: order.id),
                            ),
                          );
                        },
                        child: const Text('Confirm Received & Close Order'),
                      ),
                    ),
                  ],
                  if (canReportIssue) ...[
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                ReportIssueScreen(repo: repo, order: order),
                          ),
                        );
                      },
                      child: const Text(
                        'Report a missing or wrong item',
                        style: TextStyle(
                          color: PurchoonyColors.brandGreen,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({
    required this.label,
    required this.value,
    this.emphasize = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool emphasize;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: emphasize ? 14.5 : 13.5,
              fontWeight: emphasize ? FontWeight.w700 : FontWeight.w400,
              color: emphasize ? PurchoonyColors.ink : PurchoonyColors.inkMuted,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: emphasize ? 16 : 13.5,
            fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
            color: valueColor ?? PurchoonyColors.ink,
          ),
        ),
      ],
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: PurchoonyColors.inkMuted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13.5,
              color: PurchoonyColors.ink,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}
