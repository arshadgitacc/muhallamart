import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/order_confirmation_sound.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'order_placed_screen.dart';

/// Screen 04 — Review & Place Cash on Delivery Order
class CartCheckoutScreen extends StatefulWidget {
  const CartCheckoutScreen({
    super.key,
    required this.repo,
    required this.shop,
  });

  final PurchoonyRepository repo;
  final KiranaShop shop;

  @override
  State<CartCheckoutScreen> createState() => _CartCheckoutScreenState();
}

class _CartCheckoutScreenState extends State<CartCheckoutScreen> {
  late final TextEditingController _houseController;
  late final TextEditingController _landmarkController;
  final TextEditingController _noteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final def = widget.repo.defaultAddress;
    _houseController = TextEditingController(text: def?.houseFlat ?? '');
    _landmarkController = TextEditingController(text: def?.landmark ?? '');
  }

  @override
  void dispose() {
    _houseController.dispose();
    _landmarkController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inv = widget.repo.inventoryForShop(widget.shop.id);
    final entries = widget.repo.cartQuantities.entries.toList();
    final total = widget.repo.cartTotalForShop(widget.shop.id);
    final meetsMin = total >= widget.shop.minOrderAmount;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Review & Place Order', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            Text(
              '${widget.shop.name} · ${widget.shop.walkDistanceLabel}',
              style: const TextStyle(fontSize: 12, color: PurchoonyColors.inkMuted, fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Order Items', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  ...entries.map((entry) {
                    final invItem = inv.firstWhere((i) => i.product.id == entry.key);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${invItem.product.name} ${invItem.product.packSize} (x${entry.value})',
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                          Text(
                            formatRupees(invItem.price * entry.value),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(height: 22),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Delivery Charge', style: TextStyle(color: PurchoonyColors.inkMuted)),
                      Text('Free', style: TextStyle(color: PurchoonyColors.brandGreen, fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total to Pay (Cash)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      Text(formatRupees(total), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    ],
                  ),
                  if (!meetsMin) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Add ${formatRupees(widget.shop.minOrderAmount - total)} more to reach the shop minimum of ${formatRupees(widget.shop.minOrderAmount)}.',
                      style: const TextStyle(fontSize: 12.5, color: PurchoonyColors.warningInk),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Delivery Details', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _houseController,
                    decoration: const InputDecoration(labelText: 'House / Flat & Building'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _landmarkController,
                    decoration: const InputDecoration(labelText: 'Nearby Landmark'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _noteController,
                    decoration: const InputDecoration(
                      labelText: 'Delivery Note (optional)',
                      hintText: 'e.g. Ring bell twice or leave at door',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.payments_outlined, color: PurchoonyColors.brandGreen),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Cash on Delivery', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                        SizedBox(height: 3),
                        Text(
                          'Pay cash when delivered to your door. No UPI or card needed.',
                          style: TextStyle(fontSize: 13, color: PurchoonyColors.inkMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: !meetsMin
                  ? null
                  : () {
                      final address =
                          '${_houseController.text.trim()}, ${_landmarkController.text.trim()}';
                      final order = widget.repo.placeOrder(
                        shop: widget.shop,
                        deliveryAddress: address,
                        deliveryNote: _noteController.text.trim(),
                      );
                      playOrderConfirmationSound();
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (_) => OrderPlacedScreen(repo: widget.repo, order: order),
                        ),
                      );
                    },
              child: Text('Place COD Order · ${formatRupees(total)}'),
            ),
          ),
        ),
      ),
    );
  }
}
