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
  final TextEditingController _listNoteController = TextEditingController();
  DeliverySlot _selectedSlot = DeliverySlot.deliverNow;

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
    _listNoteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inv = widget.repo.inventoryForShop(widget.shop.id);
    final entries = widget.repo.cartForShop(widget.shop.id).entries.toList();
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
        actions: [
          IconButton(
            tooltip: 'Clear this shop cart',
            icon: const Icon(Icons.delete_outline_rounded, size: 22),
            onPressed: () {
              widget.repo.clearCart(shopId: widget.shop.id);
              Navigator.of(context).pop();
            },
          ),
        ],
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
                          ProductThumbnail(
                            name: invItem.product.name,
                            imageUrl: invItem.product.primaryImageUrl,
                            size: 40,
                            borderRadius: 8,
                          ),
                          const SizedBox(width: 10),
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
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Loose Items / Slip Note', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  const Text(
                    'Add veggies or uncataloged items (e.g. 250 g green chilli, fresh coriander).',
                    style: TextStyle(fontSize: 12.5, color: PurchoonyColors.inkMuted),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _listNoteController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      hintText: 'Type items or dictate with keyboard mic',
                    ),
                  ),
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
                  const Text('Delivery Slot or Pickup', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: DeliverySlot.values.map((slot) {
                      return ChoiceChip(
                        label: Text(slot.label),
                        selected: _selectedSlot == slot,
                        selectedColor: PurchoonyColors.brandGreenSoft,
                        onSelected: (_) => setState(() => _selectedSlot = slot),
                      );
                    }).toList(),
                  ),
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
                  const Text('Payment Method', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: PurchoonyColors.brandGreenSoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Cash on Delivery (COD)',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: PurchoonyColors.brandGreen),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Pay cash when delivered to your door. No online payment gateway or credit tab required.',
                    style: TextStyle(fontSize: 12.5, color: PurchoonyColors.inkMuted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.music_note_rounded,
                    size: 20,
                    color: PurchoonyColors.brandGreen,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Play melody on order placement',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () => playOrderConfirmationSound(enabled: true),
                    child: const Text('Test', style: TextStyle(fontSize: 13)),
                  ),
                  Switch.adaptive(
                    value: widget.repo.orderMelodyEnabled,
                    activeColor: PurchoonyColors.brandGreen,
                    onChanged: (v) => setState(() => widget.repo.orderMelodyEnabled = v),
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
                  : () async {
                      try {
                        final address =
                            '${_houseController.text.trim()}, ${_landmarkController.text.trim()}';
                        final order = widget.repo.placeOrder(
                          shop: widget.shop,
                          deliveryAddress: address,
                          deliveryNote: _noteController.text.trim(),
                          deliverySlot: _selectedSlot,
                          paymentMethod: PaymentMethod.cod,
                          voiceOrListNote: _listNoteController.text.trim(),
                        );
                        await playOrderConfirmationSound(
                          enabled: widget.repo.orderMelodyEnabled,
                        );
                        if (!context.mounted) return;
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => OrderPlacedScreen(repo: widget.repo, order: order),
                          ),
                        );
                      } catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Failed to place order: $e')),
                        );
                      }
                    },
              child: Text('Place COD Order · ${formatRupees(total)}'),
            ),
          ),
        ),
      ),
    );
  }
}
