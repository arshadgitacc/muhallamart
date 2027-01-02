import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'cart_checkout_screen.dart';
import 'shop_catalog_screen.dart';

/// Multi-Shop Carts view so customers can keep separate baskets per kirana
/// and review/check out each shop independently.
class MultiCartScreen extends StatelessWidget {
  const MultiCartScreen({super.key, required this.repo});

  final PurchoonyRepository repo;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        final shopIds = repo.activeCartShopIds;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              shopIds.isEmpty ? 'My Carts' : 'My Carts (${shopIds.length})',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            actions: [
              if (shopIds.length > 1)
                TextButton(
                  onPressed: () => repo.clearCart(),
                  child: const Text(
                    'Clear all',
                    style: TextStyle(color: PurchoonyColors.inkMuted, fontSize: 13),
                  ),
                ),
            ],
          ),
          body: shopIds.isEmpty
              ? const EmptyStateView(
                  icon: Icons.shopping_cart_outlined,
                  title: 'No active shop carts',
                  subtitle: 'Add items from one or more nearby kiranas — each shop keeps its own cart.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: shopIds.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, idx) {
                    final shopId = shopIds[idx];
                    final match = repo.shops.where((s) => s.id == shopId);
                    if (match.isEmpty) return const SizedBox.shrink();
                    final shop = match.first;
                    final cart = repo.cartForShop(shop.id);
                    final inv = repo.inventoryForShop(shop.id);
                    final itemCount = repo.cartItemCountForShop(shop.id);
                    final total = repo.cartTotalForShop(shop.id);
                    final meetsMin = total >= shop.minOrderAmount;

                    final previewItems = cart.entries
                        .take(3)
                        .map((e) {
                          final hit = inv.where((i) => i.product.id == e.key);
                          return hit.isEmpty ? null : (item: hit.first, qty: e.value);
                        })
                        .whereType<({ShopInventoryItem item, int qty})>()
                        .toList();

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        shop.name,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: PurchoonyColors.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '$itemCount item${itemCount > 1 ? 's' : ''} · ${shop.openStatusText}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: PurchoonyColors.inkMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  formatRupees(total),
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: PurchoonyColors.ink,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ...previewItems.map(
                              (entry) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  children: [
                                    ProductThumbnail(
                                      name: entry.item.product.name,
                                      imageUrl: entry.item.product.primaryImageUrl,
                                      size: 32,
                                      borderRadius: 6,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${entry.item.product.name} ×${entry.qty}',
                                        style: const TextStyle(fontSize: 13.5),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Text(
                                      formatRupees(entry.item.price * entry.qty),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (cart.length > 3)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  '+ ${cart.length - 3} more item${cart.length - 3 > 1 ? 's' : ''}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: PurchoonyColors.inkMuted,
                                  ),
                                ),
                              ),
                            if (!meetsMin) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Add ${formatRupees(shop.minOrderAmount - total)} more for minimum order (${formatRupees(shop.minOrderAmount)}).',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: PurchoonyColors.warningInk,
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ElevatedButton(
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => CartCheckoutScreen(
                                          repo: repo,
                                          shop: shop,
                                        ),
                                      ),
                                    );
                                  },
                                  style: ElevatedButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                    padding: const EdgeInsets.symmetric(horizontal: 14),
                                  ),
                                  child: const Text('Checkout', style: TextStyle(fontSize: 13.5)),
                                ),
                                OutlinedButton(
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => ShopCatalogScreen(
                                          repo: repo,
                                          shop: shop,
                                        ),
                                      ),
                                    );
                                  },
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                    padding: const EdgeInsets.symmetric(horizontal: 14),
                                  ),
                                  child: const Text('Add Items', style: TextStyle(fontSize: 13.5)),
                                ),
                                TextButton(
                                  onPressed: () => repo.clearCart(shopId: shop.id),
                                  child: const Text(
                                    'Clear',
                                    style: TextStyle(
                                      color: PurchoonyColors.inkMuted,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}
