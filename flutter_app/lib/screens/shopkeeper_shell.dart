import 'package:flutter/material.dart';

import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import 'notifications_sheet.dart';
import 'shop_cash_history_screen.dart';
import 'shopkeeper_inventory_screen.dart';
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

  @override
  Widget build(BuildContext context) {
    final screens = [
      ShopkeeperReviewScreen(repo: widget.repo),
      ShopkeeperPackingScreen(repo: widget.repo),
      ShopkeeperInventoryScreen(repo: widget.repo),
      ShopCashHistoryScreen(repo: widget.repo),
    ];

    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final shop = widget.repo.activeShop;
        return Scaffold(
          appBar: AppBar(
            backgroundColor: PurchoonyColors.shopHeader,
            foregroundColor: Colors.white,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(shop.name, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                const Text(
                  'Purchoony Shopkeeper',
                  style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12, fontWeight: FontWeight.w400),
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
                  child: const Icon(Icons.notifications_outlined, color: Colors.white),
                ),
              ),
              TextButton(
                onPressed: widget.onSwitchToCustomerMode,
                child: const Text(
                  'Customer',
                  style: TextStyle(color: Color(0xFF86EFAC), fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          body: screens[_index],
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            backgroundColor: Colors.white,
            indicatorColor: PurchoonyColors.brandGreenSoft,
            onDestinationSelected: (idx) => setState(() => _index = idx),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.inbox_outlined),
                selectedIcon: Icon(Icons.inbox, color: PurchoonyColors.brandGreen),
                label: 'New',
              ),
              NavigationDestination(
                icon: Icon(Icons.local_shipping_outlined),
                selectedIcon: Icon(Icons.local_shipping, color: PurchoonyColors.brandGreen),
                label: 'Packing',
              ),
              NavigationDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon: Icon(Icons.inventory_2, color: PurchoonyColors.brandGreen),
                label: 'Stock',
              ),
              NavigationDestination(
                icon: Icon(Icons.payments_outlined),
                selectedIcon: Icon(Icons.payments, color: PurchoonyColors.brandGreen),
                label: 'Cash',
              ),
            ],
          ),
        );
      },
    );
  }
}
