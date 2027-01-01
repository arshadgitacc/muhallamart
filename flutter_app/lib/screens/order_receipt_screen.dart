import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'report_issue_screen.dart';
import 'shop_catalog_screen.dart';

/// Complete Order Details & Cash on Delivery Receipt screen.
/// Works for both active orders and past (closed/cancelled) orders.
class OrderReceiptScreen extends StatelessWidget {
  const OrderReceiptScreen({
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
            appBar: AppBar(title: const Text('Order Receipt')),
            body: const EmptyStateView(
              icon: Icons.receipt_long_outlined,
              title: 'Order not found',
              subtitle: 'Please return to My Orders.',
            ),
          );
        }

        final billDelta = order.adjustedTotal - order.originalTotal;
        final isClosed = order.status == OrderStatus.closed;
        final isCancelled = order.status == OrderStatus.cancelled;
        final canReportIssue =
            order.status == OrderStatus.delivered || isClosed;

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Receipt · #${order.orderCode}',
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
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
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
                          'Closed ${formatDateTime(order.closedAt!)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: PurchoonyColors.inkMuted,
                          ),
                        ),
                      ],
                      if (order.deliveryRating != null) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            ...List.generate(
                              5,
                              (i) => Icon(
                                i < order.deliveryRating!
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                size: 18,
                                color: PurchoonyColors.brandGreen,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Rated ${order.deliveryRating}/5',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: PurchoonyColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Shop phone: ${order.shopPhone}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: PurchoonyColors.ink,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () =>
                                callPhoneNumber(context, order.shopPhone),
                            icon: const Icon(Icons.call_outlined, size: 16),
                            label: const Text('Call Shop'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Itemized Products List
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Products in Order',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${order.items.length} item${order.items.length == 1 ? '' : 's'}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: PurchoonyColors.inkMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ...order.items.map((item) {
                        final isMissing =
                            item.availability == ItemAvailability.missing;
                        final acceptedSub = isMissing &&
                            item.customerChoice ==
                                CustomerMissingChoice.acceptedSubstitute &&
                            item.substituteName != null;
                        final removed = isMissing && !acceptedSub;

                        return Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: const BoxDecoration(
                            border: Border(
                              top: BorderSide(color: Color(0xFFF0F0F2)),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ProductThumbnail(
                                name: acceptedSub && item.substituteName != null
                                    ? item.substituteName!
                                    : item.productName,
                                size: 48,
                                borderRadius: 10,
                                dimmed: removed,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${item.productName} · ${item.packSize}',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        decoration: removed
                                            ? TextDecoration.lineThrough
                                            : null,
                                        color: removed
                                            ? PurchoonyColors.inkMuted
                                            : PurchoonyColors.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      item.isLooseWeight && item.finalWeightKg != null
                                          ? '${formatRupees(item.unitPrice)}/kg × ${item.finalWeightKg!.toStringAsFixed(2)} kg'
                                          : '${formatRupees(item.unitPrice)} × ${item.quantity}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: PurchoonyColors.inkMuted,
                                      ),
                                    ),
                                    if (acceptedSub) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        'Replaced with ${item.substituteName} (${formatRupees(item.substitutePrice ?? item.unitPrice)} × ${item.quantity})',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: PurchoonyColors.brandGreen,
                                        ),
                                      ),
                                    ] else if (isMissing &&
                                        item.substituteName != null) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        'Suggested substitute: ${item.substituteName} (${formatRupees(item.substitutePrice ?? 0)})',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: PurchoonyColors.warningInk,
                                        ),
                                      ),
                                    ] else if (removed) ...[
                                      const SizedBox(height: 3),
                                      const Text(
                                        'Out of stock · Removed from bill',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: PurchoonyColors.danger,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                removed
                                    ? '₹0'
                                    : formatRupees(item.lineTotal),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: removed
                                      ? PurchoonyColors.inkMuted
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

              // Bill Summary Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Bill Summary',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _ReceiptRow(
                        label: 'Original item total',
                        value: formatRupees(order.originalTotal),
                      ),
                      if (billDelta != 0) ...[
                        const SizedBox(height: 6),
                        _ReceiptRow(
                          label: billDelta < 0
                              ? 'Missing / removed adjustment'
                              : 'Substitute price adjustment',
                          value: billDelta < 0
                              ? '−${formatRupees(billDelta.abs())}'
                              : '+${formatRupees(billDelta)}',
                          valueColor: billDelta < 0
                              ? PurchoonyColors.brandGreen
                              : PurchoonyColors.warningInk,
                        ),
                      ],
                      const SizedBox(height: 6),
                      const _ReceiptRow(
                        label: 'Local delivery fee',
                        value: 'Free',
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1),
                      ),
                      _ReceiptRow(
                        label: isCancelled
                            ? 'Cancelled total'
                            : order.paymentMethod == PaymentMethod.khata
                                ? 'Added to Monthly Khata'
                                : (isClosed
                                    ? 'Cash paid on delivery'
                                    : 'Total cash to pay on delivery'),
                        value: isCancelled
                            ? '₹0'
                            : formatRupees(order.adjustedTotal),
                        emphasize: true,
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Delivery Details Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Delivery Details',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _DetailLine(
                        icon: Icons.person_outline_rounded,
                        text: '${order.customerName} · ${order.customerPhone}',
                      ),
                      const SizedBox(height: 8),
                      _DetailLine(
                        icon: Icons.location_on_outlined,
                        text: order.deliveryAddress,
                      ),
                      if (order.deliveryNote.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _DetailLine(
                          icon: Icons.note_outlined,
                          text: 'Note: ${order.deliveryNote}',
                        ),
                      ],
                      const SizedBox(height: 8),
                      _DetailLine(
                        icon: Icons.schedule_outlined,
                        text: 'Slot: ${order.deliverySlot.label}',
                      ),
                      if (order.voiceOrListNote.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _DetailLine(
                          icon: Icons.edit_note_outlined,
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

              const SizedBox(height: 14),

              // Full Order Activity History
              if (order.logs.isNotEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Order Timeline & Updates',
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
                              content: Text('This shop is currently unavailable.'),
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
                  if (canReportIssue)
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
              color: emphasize
                  ? PurchoonyColors.ink
                  : PurchoonyColors.inkMuted,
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
