import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'shop_catalog_screen.dart';

/// Screen 02 — Nearby Kirana Shops (no maps required)
class NearbyShopsScreen extends StatefulWidget {
  const NearbyShopsScreen({super.key, required this.repo});

  final PurchoonyRepository repo;

  @override
  State<NearbyShopsScreen> createState() => _NearbyShopsScreenState();
}

class _NearbyShopsScreenState extends State<NearbyShopsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final q = _query.trim().toLowerCase();
        final filtered = widget.repo.shops.where((shop) {
          if (q.isEmpty) return true;
          if (shop.name.toLowerCase().contains(q)) return true;
          if (shop.streetLandmark.toLowerCase().contains(q)) return true;
          return widget.repo
              .inventoryForShop(shop.id)
              .any((item) => item.isStocked && item.product.name.toLowerCase().contains(q));
        }).toList();

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 16,
            title: const Text(
              'Purchoony',
              style: TextStyle(
                color: PurchoonyColors.brandGreen,
                fontWeight: FontWeight.w800,
                fontSize: 22,
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: Text(
                    widget.repo.areaColony,
                    style: const TextStyle(
                      fontSize: 13,
                      color: PurchoonyColors.inkMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Nearby Kirana Shops',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: PurchoonyColors.ink),
              ),
              const SizedBox(height: 4),
              const Text(
                'Cash on delivery · No online payment needed',
                style: TextStyle(fontSize: 13.5, color: PurchoonyColors.inkMuted),
              ),
              const SizedBox(height: 16),
              TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'Search shops or daily items',
                  prefixIcon: Icon(Icons.search_rounded, color: PurchoonyColors.inkMuted),
                ),
              ),
              const SizedBox(height: 16),
              if (filtered.isEmpty)
                const EmptyStateView(
                  icon: Icons.storefront_outlined,
                  title: 'No matching shops found',
                  subtitle: 'Try searching another item or shop name.',
                )
              else
                ...filtered.map((shop) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ShopCard(
                        shop: shop,
                        stockedCount: widget.repo.stockedCountForShop(shop.id),
                        onOpen: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ShopCatalogScreen(
                                repo: widget.repo,
                                shop: shop,
                              ),
                            ),
                          );
                        },
                      ),
                    )),
            ],
          ),
        );
      },
    );
  }
}

class _ShopCard extends StatelessWidget {
  const _ShopCard({
    required this.shop,
    required this.stockedCount,
    required this.onOpen,
  });

  final KiranaShop shop;
  final int stockedCount;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      shop.name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: PurchoonyColors.ink,
                      ),
                    ),
                  ),
                  Text(
                    shop.isOpen ? 'Open' : 'Closed',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: shop.isOpen ? PurchoonyColors.brandGreen : PurchoonyColors.inkMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${shop.walkDistanceLabel} · Until ${shop.closeTime}',
                style: const TextStyle(fontSize: 13, color: PurchoonyColors.inkMuted),
              ),
              const SizedBox(height: 2),
              Text(
                'Min order ${formatRupees(shop.minOrderAmount)} · $stockedCount items stocked',
                style: const TextStyle(fontSize: 13, color: PurchoonyColors.inkMuted),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 38,
                child: ElevatedButton(
                  onPressed: onOpen,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Browse Shop', style: TextStyle(fontSize: 13.5)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
