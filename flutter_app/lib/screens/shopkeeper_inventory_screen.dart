import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';

enum _StockFilter { all, stocked, notStocked }

/// Screen 12 — My Shop Stock (on/off toggles & local selling prices)
class ShopkeeperInventoryScreen extends StatefulWidget {
  const ShopkeeperInventoryScreen({super.key, required this.repo});

  final PurchoonyRepository repo;

  @override
  State<ShopkeeperInventoryScreen> createState() => _ShopkeeperInventoryScreenState();
}

class _ShopkeeperInventoryScreenState extends State<ShopkeeperInventoryScreen> {
  _StockFilter _filter = _StockFilter.all;
  String _query = '';

  Future<void> _editPrice(ShopInventoryItem item) async {
    final ctrl = TextEditingController(text: item.price.toStringAsFixed(0));
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit Price · ${item.product.name}'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Selling Price (₹)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final next = double.tryParse(ctrl.text.trim());
              if (next != null && next > 0) {
                widget.repo.updateStockItem(
                  shopId: item.shopId,
                  productId: item.product.id,
                  price: next,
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

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final shop = widget.repo.activeShop;
        final allItems = widget.repo.inventoryForShop(shop.id);
        final stockedCount = allItems.where((i) => i.isStocked).length;
        final unstockedCount = allItems.length - stockedCount;

        final q = _query.trim().toLowerCase();
        final visible = allItems.where((item) {
          if (_filter == _StockFilter.stocked && !item.isStocked) return false;
          if (_filter == _StockFilter.notStocked && item.isStocked) return false;
          if (q.isEmpty) return true;
          return item.product.name.toLowerCase().contains(q) ||
              item.product.category.toLowerCase().contains(q);
        }).toList();

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Turn on only the items you keep in your shop.',
              style: TextStyle(fontSize: 13.5, color: PurchoonyColors.inkMuted),
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'Filter items to add or toggle',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text('All (${allItems.length})'),
                  selected: _filter == _StockFilter.all,
                  onSelected: (_) => setState(() => _filter = _StockFilter.all),
                ),
                ChoiceChip(
                  label: Text('Stocked ($stockedCount)'),
                  selected: _filter == _StockFilter.stocked,
                  onSelected: (_) => setState(() => _filter = _StockFilter.stocked),
                  selectedColor: PurchoonyColors.brandGreenSoft,
                ),
                ChoiceChip(
                  label: Text('Not Stocked ($unstockedCount)'),
                  selected: _filter == _StockFilter.notStocked,
                  onSelected: (_) => setState(() => _filter = _StockFilter.notStocked),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...visible.map((item) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      leading: Switch(
                        value: item.isStocked,
                        activeThumbColor: Colors.white,
                        activeTrackColor: PurchoonyColors.brandGreen,
                        onChanged: (val) => widget.repo.updateStockItem(
                          shopId: shop.id,
                          productId: item.product.id,
                          isStocked: val,
                        ),
                      ),
                      title: Text(
                        '${item.product.name} ${item.product.packSize}',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
                      ),
                      subtitle: Text(
                        item.isStocked ? 'Visible to customers' : 'Hidden from customers',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: item.isStocked ? PurchoonyColors.brandGreen : PurchoonyColors.inkMuted,
                        ),
                      ),
                      trailing: TextButton(
                        onPressed: () => _editPrice(item),
                        child: Text(
                          formatRupees(item.price),
                          style: const TextStyle(fontWeight: FontWeight.w700, color: PurchoonyColors.ink),
                        ),
                      ),
                    ),
                  ),
                )),
            const SizedBox(height: 8),
            const Text(
              'Customers can only order items switched ON here.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: PurchoonyColors.inkMuted),
            ),
          ],
        );
      },
    );
  }
}
