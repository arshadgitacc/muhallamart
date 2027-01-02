import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'shopkeeper_order_detail_screen.dart';

/// Unified Shopkeeper All Orders & Order History screen.
///
/// Displays all orders belonging to the active shopkeeper's shop with
/// primary group filters (All, Active / Current, Closed, Cancelled) and
/// individual `OrderStatus` filters, live counts, ratings, missing-item
/// indicators, and drill-down into [ShopkeeperOrderDetailScreen].
///
/// Never displays internal `#PC-xxx` order codes.
class ShopkeeperOrdersScreen extends StatefulWidget {
  const ShopkeeperOrdersScreen({
    super.key,
    required this.repo,
    this.initialFilter = ShopkeeperOrderFilter.all,
  });

  final PurchoonyRepository repo;
  final ShopkeeperOrderFilter initialFilter;

  @override
  State<ShopkeeperOrdersScreen> createState() => _ShopkeeperOrdersScreenState();
}

class _ShopkeeperOrdersScreenState extends State<ShopkeeperOrdersScreen> {
  late ShopkeeperOrderFilter _selectedFilter;

  static const List<ShopkeeperOrderFilter> _primaryFilters = [
    ShopkeeperOrderFilter.all,
    ShopkeeperOrderFilter.active,
    ShopkeeperOrderFilter.closed,
    ShopkeeperOrderFilter.cancelled,
  ];

  static const List<ShopkeeperOrderFilter> _statusFilters = [
    ShopkeeperOrderFilter.placed,
    ShopkeeperOrderFilter.reviewing,
    ShopkeeperOrderFilter.missingItemAlert,
    ShopkeeperOrderFilter.packing,
    ShopkeeperOrderFilter.outForDelivery,
    ShopkeeperOrderFilter.delivered,
  ];

  @override
  void initState() {
    super.initState();
    _selectedFilter = widget.initialFilter;
  }

  void _openOrderDetail(BuildContext context, PurchoonyOrder order) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ShopkeeperOrderDetailScreen(
          repo: widget.repo,
          orderId: order.id,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final shop = widget.repo.activeShop;
        final counts = widget.repo.orderFilterCountsForShop(shop.id);
        final filteredOrders = widget.repo.filterOrdersForShop(
          shop.id,
          _selectedFilter,
        );
        final totalForShop = counts[ShopkeeperOrderFilter.all] ?? 0;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header & Responsive Filter Bar
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'All Orders',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: PurchoonyColors.ink,
                        ),
                      ),
                      Text(
                        '$totalForShop total',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: PurchoonyColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Primary filter groups
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _primaryFilters.map((filter) {
                        final count = counts[filter] ?? 0;
                        final selected = _selectedFilter == filter;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text('${filter.label} ($count)'),
                            selected: selected,
                            selectedColor: PurchoonyColors.brandGreenSoft,
                            backgroundColor: const Color(0xFFF4F4F5),
                            side: BorderSide(
                              color: selected
                                  ? PurchoonyColors.brandGreen
                                  : Colors.transparent,
                            ),
                            labelStyle: TextStyle(
                              fontSize: 12.5,
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w600,
                              color: selected
                                  ? PurchoonyColors.brandGreen
                                  : PurchoonyColors.ink,
                            ),
                            onSelected: (_) =>
                                setState(() => _selectedFilter = filter),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Individual OrderStatus filters
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _statusFilters.map((filter) {
                        final count = counts[filter] ?? 0;
                        final selected = _selectedFilter == filter;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text('${filter.label} ($count)'),
                            selected: selected,
                            showCheckmark: false,
                            selectedColor: const Color(0xFFE0F2FE),
                            backgroundColor: Colors.white,
                            side: BorderSide(
                              color: selected
                                  ? const Color(0xFF0284C7)
                                  : PurchoonyColors.hairline,
                            ),
                            labelStyle: TextStyle(
                              fontSize: 11.5,
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w500,
                              color: selected
                                  ? const Color(0xFF0369A1)
                                  : PurchoonyColors.inkMuted,
                            ),
                            onSelected: (_) => setState(
                              () => _selectedFilter =
                                  selected ? ShopkeeperOrderFilter.all : filter,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Orders List / Empty State
            Expanded(
              child: filteredOrders.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const EmptyStateView(
                              icon: Icons.receipt_long_outlined,
                              title: 'No orders match this filter',
                              subtitle:
                                  'Try choosing another status or view all orders for your shop.',
                            ),
                            if (_selectedFilter != ShopkeeperOrderFilter.all)
                              OutlinedButton(
                                onPressed: () => setState(
                                  () => _selectedFilter =
                                      ShopkeeperOrderFilter.all,
                                ),
                                child: const Text('Show All Orders'),
                              ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: filteredOrders.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final order = filteredOrders[index];
                        return _ShopkeeperOrderCard(
                          order: order,
                          onTap: () => _openOrderDetail(context, order),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _ShopkeeperOrderCard extends StatelessWidget {
  const _ShopkeeperOrderCard({
    required this.order,
    required this.onTap,
  });

  final PurchoonyOrder order;
  final VoidCallback onTap;

  String _itemSummary(PurchoonyOrder order) {
    if (order.items.isEmpty) {
      return order.voiceOrListNote.trim().isNotEmpty
          ? order.voiceOrListNote.trim()
          : 'No items listed';
    }
    final names = order.items.map((i) => i.productName).take(2).join(', ');
    if (order.items.length > 2) {
      return '$names +${order.items.length - 2} more';
    }
    return names;
  }

  @override
  Widget build(BuildContext context) {
    final isCancelled = order.status == OrderStatus.cancelled;
    final hasMissing = order.missingCount > 0;
    final isOutstandingCod = order.paymentMethod == PaymentMethod.cod &&
        !isCancelled &&
        !order.cashCollected &&
        (order.status == OrderStatus.outForDelivery ||
            order.status == OrderStatus.delivered ||
            order.status == OrderStatus.closed);

    return Card(
      color: isCancelled ? const Color(0xFFF8F8FA) : Colors.white,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1: Customer name & Adjusted Total
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          order.customerName,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: isCancelled
                                ? PurchoonyColors.inkMuted
                                : PurchoonyColors.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatDateTime(order.placedAt),
                          style: const TextStyle(
                            fontSize: 12,
                            color: PurchoonyColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        isCancelled ? '₹0' : formatRupees(order.adjustedTotal),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: isCancelled
                              ? PurchoonyColors.inkMuted
                              : PurchoonyColors.ink,
                        ),
                      ),
                      Text(
                        order.paymentMethod == PaymentMethod.khata
                            ? 'Khata'
                            : 'COD',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: PurchoonyColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Row 2: Product count & summary
              Text(
                '${order.items.length} product${order.items.length == 1 ? '' : 's'} · ${_itemSummary(order)}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  color: PurchoonyColors.inkMuted,
                ),
              ),
              const SizedBox(height: 10),
              // Row 3: Status, missing indicator, cash indicator, rating
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusLabelText(status: order.status),
                  if (hasMissing)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: PurchoonyColors.warningBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${order.missingCount} missing item${order.missingCount == 1 ? '' : 's'}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: PurchoonyColors.warningInk,
                        ),
                      ),
                    ),
                  if (isOutstandingCod)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'COD pending',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFB91C1C),
                        ),
                      ),
                    ),
                  if (order.deliveryRating != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 15,
                          color: PurchoonyColors.brandGreen,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${order.deliveryRating}/5',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: PurchoonyColors.ink,
                          ),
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
