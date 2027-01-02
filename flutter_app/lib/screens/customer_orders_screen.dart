import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'order_delivered_screen.dart';
import 'order_receipt_screen.dart';
import 'shop_catalog_screen.dart';

/// Screen 07 — Redesigned Customer Orders & Order History with Filter Tabs
class CustomerOrdersScreen extends StatefulWidget {
  const CustomerOrdersScreen({
    super.key,
    required this.repo,
  });

  final PurchoonyRepository repo;

  @override
  State<CustomerOrdersScreen> createState() => _CustomerOrdersScreenState();
}

class _CustomerOrdersScreenState extends State<CustomerOrdersScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final repo = widget.repo;
        final allOrders = repo.customerOrders;

        final activeOrders = allOrders.where((o) => o.status.isActive).toList();
        final completedOrders = allOrders
            .where((o) =>
                o.status == OrderStatus.delivered ||
                o.status == OrderStatus.closed)
            .toList();
        final cancelledOrders =
            allOrders.where((o) => o.status == OrderStatus.cancelled).toList();

        return Scaffold(
          appBar: AppBar(
            title: const Text('My Orders'),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: TabBar(
                controller: _tabController,
                isScrollable: true,
                labelColor: PurchoonyColors.brandGreen,
                unselectedLabelColor: PurchoonyColors.inkMuted,
                indicatorColor: PurchoonyColors.brandGreen,
                tabs: [
                  Tab(text: 'All (${allOrders.length})'),
                  Tab(text: 'Active (${activeOrders.length})'),
                  Tab(text: 'Completed (${completedOrders.length})'),
                  Tab(text: 'Cancelled (${cancelledOrders.length})'),
                ],
              ),
            ),
          ),
          body: TabBarView(
            controller: _tabController,
            children: [
              _OrderListView(repo: repo, orders: allOrders),
              _OrderListView(repo: repo, orders: activeOrders),
              _OrderListView(repo: repo, orders: completedOrders),
              _OrderListView(repo: repo, orders: cancelledOrders),
            ],
          ),
        );
      },
    );
  }
}

class _OrderListView extends StatelessWidget {
  const _OrderListView({required this.repo, required this.orders});

  final PurchoonyRepository repo;
  final List<PurchoonyOrder> orders;

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty) {
      return const EmptyStateView(
        icon: Icons.receipt_long_outlined,
        title: 'No orders found',
        subtitle: 'Your order history will appear here once placed.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: orders.length,
      itemBuilder: (context, index) {
        final order = orders[index];
        final shop = repo.shops.firstWhere(
          (s) => s.id == order.shopId,
          orElse: () => KiranaShop(
            id: order.shopId,
            name: order.shopName,
            ownerName: '',
            phone: '',
            streetLandmark: '',
            areaColony: '',
            walkDistanceLabel: '',
            openTime: '',
            closeTime: '',
            minOrderAmount: 0,
            categories: [],
          ),
        );

        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _OrderCard(
            order: order,
            shop: shop,
            onOpen: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => OrderReceiptScreen(
                    repo: repo,
                    orderId: order.id,
                  ),
                ),
              );
            },
            onTrack: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => OrderReceiptScreen(
                    repo: repo,
                    orderId: order.id,
                    initialShowTracking: true,
                  ),
                ),
              );
            },
            onViewReceipt: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => OrderReceiptScreen(
                    repo: repo,
                    orderId: order.id,
                  ),
                ),
              );
            },
            onConfirmDelivered: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => OrderDeliveredScreen(
                    repo: repo,
                    orderId: order.id,
                  ),
                ),
              );
            },
            onReorder: () {
              repo.reorderToCart(order);
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ShopCatalogScreen(repo: repo, shop: shop),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.order,
    required this.shop,
    required this.onOpen,
    required this.onTrack,
    required this.onViewReceipt,
    required this.onConfirmDelivered,
    required this.onReorder,
  });

  final PurchoonyOrder order;
  final KiranaShop shop;
  final VoidCallback onOpen;
  final VoidCallback onTrack;
  final VoidCallback onViewReceipt;
  final VoidCallback onConfirmDelivered;
  final VoidCallback onReorder;

  @override
  Widget build(BuildContext context) {
    final needsAction = order.status == OrderStatus.missingItemAlert;
    final isDeliveredWaitingConfirmation =
        order.status == OrderStatus.delivered;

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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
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
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: shop.storefrontPhoto.startsWith('assets/')
                        ? Image.asset(
                            shop.storefrontPhoto,
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: 48,
                              height: 48,
                              color: const Color(0xFFF3F4F2),
                              child: const Icon(Icons.storefront_outlined,
                                  color: PurchoonyColors.inkSubtle, size: 22),
                            ),
                          )
                        : Image.network(
                            shop.storefrontPhoto,
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: 48,
                              height: 48,
                              color: const Color(0xFFF3F4F2),
                              child: const Icon(Icons.storefront_outlined,
                                  color: PurchoonyColors.inkSubtle, size: 22),
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          order.shopName,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '#${order.orderCode} · ${formatRupees(order.adjustedTotal)} COD · ${formatTime(order.placedAt)}',
                          style: const TextStyle(
                              fontSize: 12.5, color: PurchoonyColors.inkMuted),
                        ),
                      ],
                    ),
                  ),
                  StatusLabelText(status: order.status),
                ],
              ),
              const SizedBox(height: 12),
              // Item Thumbnails strip
              Row(
                children: [
                  ...order.items.take(3).map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ProductThumbnail(
                            name:
                                item.availability == ItemAvailability.missing &&
                                        item.customerChoice ==
                                            CustomerMissingChoice
                                                .acceptedSubstitute &&
                                        item.substituteName != null
                                    ? item.substituteName!
                                    : item.productName,
                            size: 34,
                            borderRadius: 8,
                            dimmed: item.availability ==
                                    ItemAvailability.missing &&
                                item.customerChoice !=
                                    CustomerMissingChoice.acceptedSubstitute,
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
                        style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: PurchoonyColors.inkMuted),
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
                      style: const TextStyle(
                          fontSize: 12.5, color: PurchoonyColors.inkMuted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 10),
              // Action Buttons Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: onViewReceipt,
                    icon: const Icon(Icons.receipt_long_outlined, size: 16),
                    label: const Text('View Receipt'),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (order.status.isActive) ...[
                        if (isDeliveredWaitingConfirmation)
                          ElevatedButton(
                            onPressed: onConfirmDelivered,
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            child: const Text('Confirm'),
                          )
                        else
                          ElevatedButton.icon(
                            onPressed: onTrack,
                            icon: const Icon(Icons.local_shipping_outlined,
                                size: 15),
                            label: const Text('Track Order'),
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                            ),
                          ),
                      ] else ...[
                        OutlinedButton(
                          onPressed: onReorder,
                          style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 36)),
                          child: const Text('Reorder'),
                        ),
                      ],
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
