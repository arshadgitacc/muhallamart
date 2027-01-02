import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../services/scan_feedback.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'notifications_sheet.dart';
import 'shop_cash_history_screen.dart';
import 'shopkeeper_inventory_screen.dart';
import 'shopkeeper_orders_screen.dart';
import 'shopkeeper_packing_screen.dart';
import 'shopkeeper_review_screen.dart';

class ShopkeeperShell extends StatefulWidget {
  const ShopkeeperShell({
    super.key,
    required this.repo,
    required this.onSwitchToCustomerMode,
  });

  final PurchoonyRepository repo;
  final VoidCallback onSwitchToCustomerMode;

  @override
  State<ShopkeeperShell> createState() => _ShopkeeperShellState();
}

class _ShopkeeperShellState extends State<ShopkeeperShell> {
  int _index = 0;
  bool _showingNewOrderDialog = false;

  @override
  void initState() {
    super.initState();
    widget.repo.addListener(_onRepoChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkForNewOrderPopup();
    });
  }

  @override
  void dispose() {
    widget.repo.removeListener(_onRepoChanged);
    super.dispose();
  }

  void _onRepoChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkForNewOrderPopup();
    });
  }

  Future<void> _checkForNewOrderPopup() async {
    if (!mounted || _showingNewOrderDialog) return;
    final pendingNew = widget.repo.unacknowledgedNewOrders;
    if (pendingNew.isEmpty) return;

    final order = pendingNew.first;
    widget.repo.acknowledgeShopOrderAlert(order.id);
    _showingNewOrderDialog = true;

    playIncomingOrderAlertSound(enabled: widget.repo.incomingAlertSoundEnabled);

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              const CircleAvatar(
                radius: 16,
                backgroundColor: PurchoonyColors.brandGreenSoft,
                child: Icon(
                  Icons.notifications_active_rounded,
                  size: 18,
                  color: PurchoonyColors.brandGreen,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'New Order from ${order.customerName}!',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${order.customerName} · ${order.deliverySlot.label}',
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                order.deliveryAddress,
                style: const TextStyle(
                    fontSize: 12.5, color: PurchoonyColors.inkMuted),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: PurchoonyColors.brandGreenSoft.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${order.items.length} item(s) · ${formatRupees(order.originalTotal)} (${order.paymentMethod.label})',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: PurchoonyColors.brandGreen,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      order.items
                          .map((i) => '${i.productName} ×${i.quantity}')
                          .join(', '),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12.5, color: PurchoonyColors.ink),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                if (mounted) setState(() => _index = 0);
              },
              child: const Text('Review Items'),
            ),
            ElevatedButton(
              onPressed: () {
                widget.repo.shopReviewSubmit(
                  orderId: order.id,
                  sendMissingAlert: false,
                );
                Navigator.pop(ctx);
                if (mounted) setState(() => _index = 1);
              },
              child: const Text('Accept & Pack'),
            ),
          ],
        ),
      );
    } finally {
      _showingNewOrderDialog = false;
    }

    if (mounted && widget.repo.unacknowledgedNewOrders.isNotEmpty) {
      _checkForNewOrderPopup();
    }
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      ShopkeeperReviewScreen(repo: widget.repo),
      ShopkeeperPackingScreen(repo: widget.repo),
      ShopkeeperOrdersScreen(repo: widget.repo),
      ShopkeeperInventoryScreen(repo: widget.repo),
      ShopCashHistoryScreen(repo: widget.repo),
    ];

    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final shop = widget.repo.activeShop;
        final pendingReviewCount = widget.repo.pendingReviewCountForActiveShop;
        return Scaffold(
          appBar: AppBar(
            backgroundColor: PurchoonyColors.shopHeader,
            foregroundColor: Colors.white,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(shop.name,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700)),
                const Text(
                  'Purchoony Shopkeeper',
                  style: TextStyle(
                      color: Color(0xFFCBD5E1),
                      fontSize: 12,
                      fontWeight: FontWeight.w400),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Order alerts',
                onPressed: () => showNotificationsSheet(context, widget.repo),
                icon: Badge(
                  isLabelVisible: widget.repo.unreadNotificationCount > 0,
                  label: Text('${widget.repo.unreadNotificationCount}'),
                  child: const Icon(Icons.notifications_outlined,
                      color: Colors.white),
                ),
              ),
              if (widget.repo.canSwitchRole)
                TextButton(
                  onPressed: widget.onSwitchToCustomerMode,
                  child: const Text(
                    'Customer',
                    style: TextStyle(
                        color: Color(0xFF86EFAC), fontWeight: FontWeight.w600),
                  ),
                ),
              IconButton(
                tooltip: 'Sign out',
                onPressed: () => widget.repo.signOut(),
                icon: const Icon(Icons.logout_rounded, color: Colors.white),
              ),
            ],
          ),
          body: screens[_index],
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            backgroundColor: Colors.white,
            indicatorColor: PurchoonyColors.brandGreenSoft,
            onDestinationSelected: (idx) => setState(() => _index = idx),
            destinations: [
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: pendingReviewCount > 0,
                  label: Text('$pendingReviewCount'),
                  child: const Icon(Icons.inbox_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: pendingReviewCount > 0,
                  label: Text('$pendingReviewCount'),
                  child: const Icon(Icons.inbox,
                      color: PurchoonyColors.brandGreen),
                ),
                label: 'New',
              ),
              const NavigationDestination(
                icon: Icon(Icons.local_shipping_outlined),
                selectedIcon: Icon(Icons.local_shipping,
                    color: PurchoonyColors.brandGreen),
                label: 'Packing',
              ),
              const NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon:
                    Icon(Icons.receipt_long, color: PurchoonyColors.brandGreen),
                label: 'Orders',
              ),
              const NavigationDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon:
                    Icon(Icons.inventory_2, color: PurchoonyColors.brandGreen),
                label: 'Stock',
              ),
              const NavigationDestination(
                icon: Icon(Icons.payments_outlined),
                selectedIcon:
                    Icon(Icons.payments, color: PurchoonyColors.brandGreen),
                label: 'Cash',
              ),
            ],
          ),
        );
      },
    );
  }
}
