import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'cart_checkout_screen.dart';

/// Screen 03 — Shop Catalog & Basket (respects per-shop stocked items)
class ShopCatalogScreen extends StatefulWidget {
  const ShopCatalogScreen({
    super.key,
    required this.repo,
    required this.shop,
  });

  final PurchoonyRepository repo;
  final KiranaShop shop;

  @override
  State<ShopCatalogScreen> createState() => _ShopCatalogScreenState();
}

class _ShopCatalogScreenState extends State<ShopCatalogScreen> {
  String _selectedCategory = 'All';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final inventory = widget.repo.inventoryForShop(widget.shop.id);
        final categories = <String>{'All', ...inventory.map((i) => i.product.category)}.toList();
        final visible = inventory.where((i) {
          if (_selectedCategory == 'All') return true;
          return i.product.category == _selectedCategory;
        }).toList();

        final sameShopCart = widget.repo.cartShopId == widget.shop.id;
        final itemCount = sameShopCart ? widget.repo.cartItemCount : 0;
        final total = sameShopCart ? widget.repo.cartTotalForShop(widget.shop.id) : 0.0;

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.shop.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text(
                  '${widget.shop.walkDistanceLabel} · Min ${formatRupees(widget.shop.minOrderAmount)} · COD',
                  style: const TextStyle(fontSize: 12, color: PurchoonyColors.inkMuted, fontWeight: FontWeight.w400),
                ),
              ],
            ),
          ),
          body: Column(
            children: [
              // Category filter strip
              SizedBox(
                height: 52,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  itemCount: categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final cat = categories[idx];
                    final selected = cat == _selectedCategory;
                    return ChoiceChip(
                      label: Text(cat),
                      selected: selected,
                      onSelected: (_) => setState(() => _selectedCategory = cat),
                      selectedColor: PurchoonyColors.brandGreen,
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : PurchoonyColors.ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      side: BorderSide(color: selected ? PurchoonyColors.brandGreen : PurchoonyColors.hairline),
                    );
                  },
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                  itemCount: visible.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, idx) {
                    final item = visible[idx];
                    final qty = sameShopCart ? (widget.repo.cartQuantities[item.product.id] ?? 0) : 0;
                    return _CatalogRow(
                      item: item,
                      quantity: qty,
                      onChangeQty: (next) =>
                          widget.repo.setCartQuantity(widget.shop.id, item.product.id, next),
                    );
                  },
                ),
              ),
            ],
          ),
          bottomSheet: itemCount == 0
              ? null
              : Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                  color: PurchoonyColors.brandGreen,
                  child: SafeArea(
                    top: false,
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$itemCount item${itemCount > 1 ? 's' : ''} · ${formatRupees(total)}',
                                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
                              ),
                              const Text(
                                'Cash on Delivery',
                                style: TextStyle(color: Color(0xFFD1FAE5), fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        ElevatedButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => CartCheckoutScreen(
                                  repo: widget.repo,
                                  shop: widget.shop,
                                ),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: PurchoonyColors.brandGreen,
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                          ),
                          child: const Text('Review Order'),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _CatalogRow extends StatelessWidget {
  const _CatalogRow({
    required this.item,
    required this.quantity,
    required this.onChangeQty,
  });

  final ShopInventoryItem item;
  final int quantity;
  final ValueChanged<int> onChangeQty;

  @override
  Widget build(BuildContext context) {
    final stocked = item.isStocked;
    return Card(
      color: stocked ? Colors.white : const Color(0xFFF4F4F5),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: stocked ? PurchoonyColors.brandGreenSoft : const Color(0xFFE4E4E7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.inventory_2_outlined,
                color: stocked ? PurchoonyColors.brandGreen : PurchoonyColors.inkSubtle,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${item.product.name} ${item.product.packSize}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: stocked ? PurchoonyColors.ink : PurchoonyColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    stocked
                        ? '${formatRupees(item.price)} · In stock'
                        : '${formatRupees(item.price)} · Not stocked here',
                    style: TextStyle(
                      fontSize: 13,
                      color: stocked ? PurchoonyColors.brandGreen : PurchoonyColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (!stocked)
              const SizedBox.shrink()
            else if (quantity == 0)
              OutlinedButton(
                onPressed: () => onChangeQty(1),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(68, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: const Text('Add'),
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: PurchoonyColors.brandGreen,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: () => onChangeQty(quantity - 1),
                      icon: const Icon(Icons.remove, color: Colors.white, size: 18),
                      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                      padding: EdgeInsets.zero,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '$quantity',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      onPressed: () => onChangeQty(quantity + 1),
                      icon: const Icon(Icons.add, color: Colors.white, size: 18),
                      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
