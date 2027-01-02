import 'dart:async';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../services/scan_feedback.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'shopkeeper_order_detail_screen.dart';

/// Screen 13 — Incoming Order Review (Available / Missing toggles + auto COD total)
class ShopkeeperReviewScreen extends StatefulWidget {
  const ShopkeeperReviewScreen({super.key, required this.repo});

  final PurchoonyRepository repo;

  @override
  State<ShopkeeperReviewScreen> createState() => _ShopkeeperReviewScreenState();
}

class _ShopkeeperReviewScreenState extends State<ShopkeeperReviewScreen> {
  Timer? _waitRefreshTimer;

  @override
  void initState() {
    super.initState();
    _waitRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _waitRefreshTimer?.cancel();
    super.dispose();
  }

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

  DateTime _missingAlertSentAt(PurchoonyOrder order) {
    for (final log in order.logs.reversed) {
      if (log.status == OrderStatus.missingItemAlert) {
        return log.timestamp;
      }
    }
    return order.placedAt;
  }

  Future<void> _handleShopkeeperCancel(
    BuildContext context,
    PurchoonyOrder order, {
    required bool awaitingCustomer,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final reason = await showShopkeeperCancelDialog(
      context,
      order,
      awaitingCustomer: awaitingCustomer,
    );
    if (reason == null || !mounted) return;
    widget.repo.cancelOrder(order.id, note: 'Cancelled by shopkeeper: $reason');
    messenger.showSnackBar(
      SnackBar(content: Text('Order for ${order.customerName} cancelled.')),
    );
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
            subtitle:
                'New Cash on Delivery orders from nearby homes will appear here.',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: pending.length + 1,
          separatorBuilder: (_, __) => const SizedBox(height: 14),
          itemBuilder: (context, idx) {
            if (idx == 0) {
              return Card(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      const Icon(Icons.notifications_active_outlined,
                          color: PurchoonyColors.brandGreen, size: 20),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Incoming Order Alert',
                          style: TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            playIncomingOrderAlertSound(enabled: true),
                        child: const Text('Test Chime'),
                      ),
                      Switch(
                        value: widget.repo.incomingAlertSoundEnabled,
                        activeThumbColor: Colors.white,
                        activeTrackColor: PurchoonyColors.brandGreen,
                        onChanged: widget.repo.toggleIncomingAlertSound,
                      ),
                    ],
                  ),
                ),
              );
            }
            final order = pending[idx - 1];
            final awaitingCustomer =
                order.status == OrderStatus.missingItemAlert;
            final alertSentAt =
                awaitingCustomer ? _missingAlertSentAt(order) : order.placedAt;
            final waitMinutes =
                DateTime.now().difference(alertSentAt).inMinutes;
            final waitedLong = awaitingCustomer && waitMinutes >= 10;

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${order.customerName} · ${formatTime(order.placedAt)}',
                            style: const TextStyle(
                                fontSize: 15.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ShopkeeperOrderDetailScreen(
                                  repo: widget.repo,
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
                      '${order.deliverySlot.label} · ${order.paymentMethod.label}',
                      style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: PurchoonyColors.brandGreen),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      order.deliveryAddress,
                      style: const TextStyle(
                          fontSize: 13, color: PurchoonyColors.inkMuted),
                    ),
                    if (order.voiceOrListNote.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'List note: ${order.voiceOrListNote}',
                        style: const TextStyle(
                            fontSize: 12.5,
                            fontStyle: FontStyle.italic,
                            color: PurchoonyColors.ink),
                      ),
                    ],
                    if (awaitingCustomer) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: PurchoonyColors.warningBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Waiting ${formatElapsedWait(alertSentAt)} for customer reply',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: PurchoonyColors.warningInk,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              waitedLong
                                  ? 'Over 10 min without reply. Call the customer or cancel this order if unreachable.'
                                  : 'Customer was alerted about the missing item. Call them or cancel if they cannot respond.',
                              style: const TextStyle(
                                fontSize: 12,
                                color: PurchoonyColors.warningInk,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => callPhoneNumber(
                                      context, order.customerPhone),
                                  icon:
                                      const Icon(Icons.call_outlined, size: 16),
                                  label: const Text('Call Customer'),
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: () => _handleShopkeeperCancel(
                                    context,
                                    order,
                                    awaitingCustomer: true,
                                  ),
                                  style: TextButton.styleFrom(
                                    foregroundColor: const Color(0xFFB91C1C),
                                  ),
                                  child: const Text('Cancel Order'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    const Divider(height: 22),
                    ...order.items.map((item) {
                      final isMissing =
                          item.availability == ItemAvailability.missing;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            ProductThumbnail(
                              name: item.productName,
                              size: 40,
                              borderRadius: 8,
                              dimmed: isMissing,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${item.productName} ${item.packSize} (x${item.quantity})',
                                    style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  Text(
                                    formatRupees(item.originalLineTotal),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        color: PurchoonyColors.inkMuted),
                                  ),
                                ],
                              ),
                            ),
                            ToggleButtons(
                              borderRadius: BorderRadius.circular(8),
                              constraints: const BoxConstraints(
                                  minHeight: 34, minWidth: 60),
                              selectedColor: Colors.white,
                              fillColor: isMissing
                                  ? PurchoonyColors.warningBorder
                                  : PurchoonyColors.brandGreen,
                              isSelected: [!isMissing, isMissing],
                              onPressed: awaitingCustomer
                                  ? null
                                  : (btnIdx) => _toggleItem(
                                        item,
                                        btnIdx == 0
                                            ? ItemAvailability.available
                                            : ItemAvailability.missing,
                                      ),
                              children: const [
                                Text('Available',
                                    style: TextStyle(fontSize: 12)),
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
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600),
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
                            style: ElevatedButton.styleFrom(
                                backgroundColor: PurchoonyColors.warningInk),
                            child:
                                const Text('Notify Customer of Missing Item'),
                          ),
                        )
                      else
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton.icon(
                            onPressed: () => widget.repo.shopReviewSubmit(
                              orderId: order.id,
                              sendMissingAlert: false,
                            ),
                            icon: const Icon(Icons.check_circle_outline,
                                size: 20),
                            label: const Text(
                              'ACCEPT ORDER & PACK',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton(
                          onPressed: () => _handleShopkeeperCancel(
                            context,
                            order,
                            awaitingCustomer: false,
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFB91C1C),
                          ),
                          child: const Text('Cancel Order'),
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
