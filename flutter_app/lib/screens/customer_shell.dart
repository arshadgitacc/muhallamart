import 'package:flutter/material.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import 'customer_home_screen.dart';
import 'customer_orders_screen.dart';
import 'customer_profile_screen.dart';

class CustomerShell extends StatefulWidget {
  const CustomerShell({
    super.key,
    required this.repo,
    required this.onSwitchToShopMode,
  });

  final PurchoonyRepository repo;
  final VoidCallback onSwitchToShopMode;

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final screens = [
      CustomerHomeScreen(repo: widget.repo),
      CustomerOrdersScreen(repo: widget.repo),
      CustomerProfileScreen(
        repo: widget.repo,
        onSwitchToShopMode: widget.onSwitchToShopMode,
      ),
    ];

    return Scaffold(
      body: screens[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        backgroundColor: Colors.white,
        indicatorColor: PurchoonyColors.brandGreenSoft,
        onDestinationSelected: (idx) => setState(() => _index = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home, color: PurchoonyColors.brandGreen),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon:
                Icon(Icons.receipt_long, color: PurchoonyColors.brandGreen),
            label: 'My Orders',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person, color: PurchoonyColors.brandGreen),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
