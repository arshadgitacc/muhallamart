import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'order_delivered_screen.dart';
import 'order_receipt_screen.dart';
import 'order_tracking_screen.dart';
import 'shop_catalog_screen.dart';

/// Screen 06 — Customer My Orders (Active & Past)
class CustomerOrdersScreen extends StatefulWidget {
  const CustomerOrdersScreen({super.key, required this.repo});

  final PurchoonyRepository repo;

  @override
  State<CustomerOrdersScreen> createState() => _CustomerOrdersScreenState();
}

class _CustomerOrdersScreenState extends State<CustomerOrdersScreen> {
  bool _showActive = true;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final active = widget.repo.orders.where((o) => o.status.isActive).toList();
        final past = widget.repo.orders.where((o) => !o.status.isActive).toList();
        final shown = _showActive ? active : past;

        return Scaffold(
          appBar: AppBar(title: const Text('My Orders')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: Text('Active (${active.length})'),
                      selected: _showActive,
                      onSelected: (_) => setState(() => _showActive = true),
                      selectedColor: PurchoonyColors.brandGreen,
                      labelStyle: TextStyle(
                        color: _showActive ? Colors.white : PurchoonyColors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ChoiceChip(
                      label: Text('Past Orders (${past.length})'),
                      selected: !_showActive,
                      onSelected: (_) => setState(() => _showActive = false),
                      selectedColor: PurchoonyColors.brandGreen,
                      labelStyle: TextStyle(
                        color: !_showActive ? Colors.white : PurchoonyColors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (shown.isEmpty)
                EmptyStateView(
                  icon: Icons.receipt_long_outlined,
                  title: _showActive ? 'No active orders' : 'No past orders yet',
                  subtitle: _showActive
                      ? 'Pick a nearby kirana shop to place a Cash on Delivery order.'
                      : 'Closed orders will appear here for easy reordering.',
                )
              else
                ...shown.map((order) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _OrderListCard(
                        order: order,
                        onOpen: () {
                          final Widget screen;
                          if (!order.status.isActive) {
                            screen = OrderReceiptScreen(
                              repo: widget.repo,
                              orderId: order.id,
                            );
                          } else if (order.status == OrderStatus.delivered) {
                            screen = OrderDeliveredScreen(
                              repo: widget.repo,
                              orderId: order.id,
                            );
                          } else {
                            screen = OrderTrackingScreen(
                              repo: widget.repo,
                              orderId: order.id,
                            );
                          }
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => screen),
                          );
                        },
                        onViewReceipt: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => OrderReceiptScreen(
                                repo: widget.repo,
                                orderId: order.id,
                              ),
                            ),
                          );
                        },
                        onReorder: () {
                          widget.repo.reorderToCart(order);
                          final shop = widget.repo.shops.firstWhere((s) => s.id == order.shopId);
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ShopCatalogScreen(repo: widget.repo, shop: shop),
                            ),
                          );
                        },
                      ),
                    )),
            ],
          ),
        );
      },
    );
  }
}

class _OrderListCard extends StatelessWidget {
  const _OrderListCard({
    required this.order,
    required this.onOpen,
    required this.onViewReceipt,
    required this.onReorder,
  });

  final PurchoonyOrder order;
  final VoidCallback onOpen;
  final VoidCallback onViewReceipt;
  final VoidCallback onReorder;

  @override
  Widget build(BuildContext context) {
    final needsAction = order.status == OrderStatus.missingItemAlert;

    return Card(
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (needsAction) ...[
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: PurchoonyColors.warningBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Action needed · ${order.missingCount} item missing',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: PurchoonyColors.warningInk,
                    ),
                  ),
                ),
              ],
              Text(
                order.shopName,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                '#${order.orderCode} · ${formatRupees(order.adjustedTotal)} COD · ${formatTime(order.placedAt)}',
                style: const TextStyle(fontSize: 13, color: PurchoonyColors.inkMuted),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  ...order.items.take(3).map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ProductThumbnail(
                            name: item.availability == ItemAvailability.missing &&
                                    item.customerChoice == CustomerMissingChoice.acceptedSubstitute &&
                                    item.substituteName != null
                                ? item.substituteName!
                                : item.productName,
                            size: 34,
                            borderRadius: 8,
                            dimmed: item.availability == ItemAvailability.missing &&
                                item.customerChoice != CustomerMissingChoice.acceptedSubstitute,
                          ),
                        ),
                      ),
                  if (order.items.length > 3)
                    Container(
                      width: 34,
                      height: 34,
                      margin: const EdgeInsets.only(right: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4F4F5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: PurchoonyColors.hairline),
                      ),
                      child: Text(
                        '+${order.items.length - 3}',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: PurchoonyColors.inkMuted),
                      ),
                    ),
                  Expanded(
                    child: Text(
                      order.items
                          .take(2)
                          .map((i) => '${i.productName} ×${i.quantity}')
                          .join(', ') +
                          (order.items.length > 2
                              ? ' +${order.items.length - 2} more'
                              : ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: PurchoonyColors.inkMuted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  StatusLabelText(status: order.status),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: onViewReceipt,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        child: const Text(
                          'Receipt',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (order.status.isActive)
                        Text(
                          needsAction
                              ? 'Respond'
                              : (order.status == OrderStatus.delivered
                                  ? 'Confirm'
                                  : 'Track'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: PurchoonyColors.brandGreen,
                          ),
                        )
                      else
                        OutlinedButton(
                          onPressed: onReorder,
                          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 34)),
                          child: const Text('Reorder', style: TextStyle(fontSize: 13)),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
