import 'package:flutter/material.dart';

import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';

/// Screen 10 — Customer Profile & Saved Addresses
class CustomerProfileScreen extends StatelessWidget {
  const CustomerProfileScreen({
    super.key,
    required this.repo,
    required this.onSwitchToShopMode,
  });

  final PurchoonyRepository repo;
  final VoidCallback onSwitchToShopMode;

  Future<void> _showAddAddressDialog(BuildContext context) async {
    final labelCtrl = TextEditingController(text: 'Home');
    final houseCtrl = TextEditingController();
    final landmarkCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Delivery Address'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: labelCtrl, decoration: const InputDecoration(labelText: 'Label (Home / Parents)')),
            const SizedBox(height: 10),
            TextField(controller: houseCtrl, decoration: const InputDecoration(labelText: 'Flat / House / Building')),
            const SizedBox(height: 10),
            TextField(controller: landmarkCtrl, decoration: const InputDecoration(labelText: 'Nearby Landmark')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (houseCtrl.text.trim().isNotEmpty) {
                repo.addAddress(
                  label: labelCtrl.text.trim().isEmpty ? 'Other' : labelCtrl.text.trim(),
                  houseFlat: houseCtrl.text.trim(),
                  landmark: landmarkCtrl.text.trim(),
                );
              }
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _showSettleKhataDialog(BuildContext context) async {
    final amountCtrl = TextEditingController(text: '500');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Record Khata Payment'),
        content: TextField(
          controller: amountCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Cash Paid (₹)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final amt = double.tryParse(amountCtrl.text.trim());
              if (amt != null && amt > 0) {
                repo.settleKhataPayment(amt);
              }
              Navigator.pop(ctx);
            },
            child: const Text('Record Payment'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Profile & Addresses'),
            actions: const [
              Padding(
                padding: EdgeInsets.only(right: 16),
                child: Center(
                  child: Text(
                    'Purchoony',
                    style: TextStyle(color: PurchoonyColors.brandGreen, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(repo.customerName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      if (repo.currentAccount != null) ...[
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                repo.currentAccount!.email,
                                style: const TextStyle(color: PurchoonyColors.inkMuted),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (repo.isEmailVerified) ...[
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.verified_rounded,
                                size: 16,
                                color: PurchoonyColors.brandGreen,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                      ],
                      Text(repo.customerPhone, style: const TextStyle(color: PurchoonyColors.inkMuted)),
                      const SizedBox(height: 2),
                      Text('Area: ${repo.areaColony}', style: const TextStyle(color: PurchoonyColors.inkMuted)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text('Saved Delivery Addresses', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              ...repo.addresses.map((addr) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        title: Text(
                          addr.isDefault ? '${addr.label} (Default)' : addr.label,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(addr.fullLine),
                        trailing: addr.isDefault
                            ? const Icon(Icons.check_circle, color: PurchoonyColors.brandGreen)
                            : TextButton(
                                onPressed: () => repo.setDefaultAddress(addr.id),
                                child: const Text('Use'),
                              ),
                      ),
                    ),
                  )),
              OutlinedButton.icon(
                onPressed: () => _showAddAddressDialog(context),
                icon: const Icon(Icons.add),
                label: const Text('Add New Address'),
              ),
              const SizedBox(height: 22),
              const Text('Monthly Khata (Credit Tab)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Balance Due', style: TextStyle(color: PurchoonyColors.inkMuted)),
                          Text(
                            formatRupees(repo.khataBalance),
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                      const Divider(height: 18),
                      ...repo.khataEntries.take(3).map((e) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    '${e.dateLabel} · ${e.description}',
                                    style: const TextStyle(fontSize: 12.5),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  e.amount < 0 ? '−${formatRupees(e.amount.abs())}' : '+${formatRupees(e.amount)}',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: e.amount < 0 ? PurchoonyColors.brandGreen : PurchoonyColors.ink,
                                  ),
                                ),
                              ],
                            ),
                          )),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: () => _showSettleKhataDialog(context),
                        child: const Text('Record Cash Settlement'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              const Text('Preferences', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              Card(
                child: Column(
                  children: [
                    const ListTile(
                      title: Text('Payment Preference'),
                      subtitle: Text('Cash on Delivery (Default)'),
                      leading: Icon(Icons.payments_outlined, color: PurchoonyColors.brandGreen),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.storefront_outlined, color: PurchoonyColors.brandGreen),
                      title: const Text('Switch to Shop Owner Mode'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: onSwitchToShopMode,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.logout_rounded, color: Color(0xFFB91C1C)),
                      title: const Text(
                        'Sign Out',
                        style: TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.w600),
                      ),
                      onTap: () => repo.signOut(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
