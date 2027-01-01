import 'dart:async';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/catalog_data_source.dart';
import '../services/purchoony_repository.dart';
import '../services/scan_feedback.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'barcode_scanner_screen.dart';

enum _StockFilter { all, stocked, notStocked, lowStock }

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
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() => _query = value);
    _searchDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length >= 2) {
      _searchDebounce = Timer(const Duration(milliseconds: 350), () {
        widget.repo.searchLiveCatalog(trimmed);
      });
    }
  }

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

  Future<void> _openBulkPriceDialog(KiranaShop shop) async {
    final allItems = widget.repo.inventoryForShop(shop.id);
    final categories = allItems.map((i) => i.product.category).toSet().toList();
    String selectedCat = categories.isNotEmpty ? categories.first : 'Atta & Rice';
    bool isPercent = true;
    final amountCtrl = TextEditingController(text: '5');

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Bulk Price Update'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedCat,
                isExpanded: true,
                items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedCat = v);
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('% Change'),
                    selected: isPercent,
                    onSelected: (_) => setDialogState(() => isPercent = true),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('₹ Change'),
                    selected: !isPercent,
                    onSelected: (_) => setDialogState(() => isPercent = false),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                decoration: const InputDecoration(labelText: 'Amount (e.g. 5 or -5)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final val = double.tryParse(amountCtrl.text.trim()) ?? 0;
                if (val != 0) {
                  final count = widget.repo.bulkUpdatePrices(
                    shopId: shop.id,
                    byCategory: true,
                    filterValue: selectedCat,
                    isPercent: isPercent,
                    amount: val,
                  );
                  Navigator.pop(ctx);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Updated $count items in $selectedCat.')),
                  );
                } else {
                  Navigator.pop(ctx);
                }
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _scanAndUpdate(KiranaShop shop) async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const BarcodeScannerScreen(
          title: 'Scan Stock Item',
          helperText: 'Scan a packet barcode to toggle stock or update its price.',
        ),
      ),
    );
    if (code == null || code.isEmpty || !mounted) return;

    final match = widget.repo.findInventoryItemByBarcode(shop.id, code);
    if (match != null) {
      await playMatchedBarcodeBeep();
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetCtx) => StatefulBuilder(
          builder: (sheetCtx, setSheetState) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ProductThumbnail(
                      name: match.product.name,
                      imageUrl: match.product.imageUrl,
                      size: 56,
                      dimmed: !match.isStocked,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${match.product.name} ${match.product.packSize}',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Barcode: $code',
                            style: const TextStyle(fontSize: 12.5, color: PurchoonyColors.inkMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: match.isStocked,
                  activeThumbColor: Colors.white,
                  activeTrackColor: PurchoonyColors.brandGreen,
                  title: const Text('In stock & visible to customers'),
                  onChanged: (val) {
                    widget.repo.updateStockItem(
                      shopId: shop.id,
                      productId: match.product.id,
                      isStocked: val,
                    );
                    setSheetState(() {});
                  },
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () {
                    Navigator.pop(sheetCtx);
                    _editPrice(match);
                  },
                  child: Text('Edit Price (${formatRupees(match.price)})'),
                ),
              ],
            ),
          ),
        ),
      );
      return;
    }

    // Unknown barcode: let shopkeeper link it to an existing catalog product once
    final allItems = widget.repo.inventoryForShop(shop.id);
    if (allItems.isEmpty) return;
    String selectedId = allItems.first.product.id;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Link New Barcode'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Barcode $code is not saved yet. Choose the matching item once so future scans toggle it instantly.',
                style: const TextStyle(fontSize: 13, color: PurchoonyColors.inkMuted),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: selectedId,
                isExpanded: true,
                items: allItems
                    .map(
                      (i) => DropdownMenuItem(
                        value: i.product.id,
                        child: Text(
                          '${i.product.name} (${i.product.packSize})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) setDialogState(() => selectedId = val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                widget.repo.assignBarcodeToProduct(
                  shopId: shop.id,
                  productId: selectedId,
                  barcode: code,
                );
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Linked $code and switched item ON.')),
                );
              },
              child: const Text('Link & Turn ON'),
            ),
          ],
        ),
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
        final lowStockCount = allItems.where((i) => i.isLowStock).length;

        final q = _query.trim().toLowerCase();
        final visible = allItems.where((item) {
          if (_filter == _StockFilter.stocked && !item.isStocked) return false;
          if (_filter == _StockFilter.notStocked && item.isStocked) return false;
          if (_filter == _StockFilter.lowStock && !item.isLowStock) return false;
          if (q.isEmpty) return true;
          return item.product.name.toLowerCase().contains(q) ||
              item.product.brand.toLowerCase().contains(q) ||
              item.product.category.toLowerCase().contains(q) ||
              item.product.searchTags.any((t) => t.toLowerCase().contains(q));
        }).toList();

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Turn on only the items you keep in your shop.',
              style: TextStyle(fontSize: 13.5, color: PurchoonyColors.inkMuted),
            ),
            const SizedBox(height: 8),
            _CatalogSourceBanner(repo: widget.repo),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: _onSearchChanged,
                    decoration: const InputDecoration(
                      hintText: 'Filter items or search',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: () => _scanAndUpdate(shop),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                    label: const Text('Scan'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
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
                  label: Text('Low Stock ($lowStockCount)'),
                  selected: _filter == _StockFilter.lowStock,
                  onSelected: (_) => setState(() => _filter = _StockFilter.lowStock),
                  selectedColor: PurchoonyColors.warningBg,
                ),
                ChoiceChip(
                  label: Text('Not Stocked ($unstockedCount)'),
                  selected: _filter == _StockFilter.notStocked,
                  onSelected: (_) => setState(() => _filter = _StockFilter.notStocked),
                ),
                ActionChip(
                  avatar: const Icon(Icons.price_change_outlined, size: 16),
                  label: const Text('Bulk Price'),
                  onPressed: () => _openBulkPriceDialog(shop),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...visible.map((item) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          ProductThumbnail(
                            name: item.product.name,
                            imageUrl: item.product.imageUrl,
                            size: 46,
                            borderRadius: 9,
                            dimmed: !item.isStocked,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${item.product.name} ${item.product.packSize}',
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.isLowStock
                                      ? 'Low stock · ${item.isStocked ? "Visible" : "Hidden"}'
                                      : (item.isStocked ? 'Visible to customers' : 'Hidden from customers'),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: item.isLowStock
                                        ? PurchoonyColors.warningInk
                                        : (item.isStocked ? PurchoonyColors.brandGreen : PurchoonyColors.inkMuted),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => _editPrice(item),
                            child: Text(
                              formatRupees(item.price),
                              style: const TextStyle(fontWeight: FontWeight.w700, color: PurchoonyColors.ink),
                            ),
                          ),
                          Switch(
                            value: item.isStocked,
                            activeThumbColor: Colors.white,
                            activeTrackColor: PurchoonyColors.brandGreen,
                            onChanged: (val) => widget.repo.updateStockItem(
                              shopId: shop.id,
                              productId: item.product.id,
                              isStocked: val,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )),
            if (widget.repo.hasMoreLiveCatalog) ...[
              const SizedBox(height: 4),
              Center(
                child: OutlinedButton.icon(
                  onPressed: widget.repo.isCatalogLoading
                      ? null
                      : () => widget.repo.loadMoreLiveCatalog(),
                  icon: widget.repo.isCatalogLoading
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_outlined, size: 16),
                  label: Text(
                    widget.repo.isCatalogLoading
                        ? 'Loading catalogue...'
                        : 'Load more master products',
                  ),
                ),
              ),
            ],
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

class _CatalogSourceBanner extends StatelessWidget {
  const _CatalogSourceBanner({required this.repo});

  final PurchoonyRepository repo;

  @override
  Widget build(BuildContext context) {
    final mode = repo.catalogMode;
    final liveCount = repo.loadedLiveProductCount;
    final total = repo.liveCatalogTotalCount;

    String label;
    Color bg;
    Color fg;
    IconData icon;

    if (mode == CatalogSourceMode.loading && repo.isCatalogLoading) {
      label = 'Connecting to Supabase master catalogue (read-only)...';
      bg = const Color(0xFFF4F4F5);
      fg = PurchoonyColors.inkMuted;
      icon = Icons.sync_rounded;
    } else if (mode == CatalogSourceMode.liveSupabase) {
      final totalText = total != null ? ' of $total active' : '';
      label = 'Live Supabase catalogue (read-only): $liveCount$totalText loaded';
      bg = PurchoonyColors.brandGreenSoft;
      fg = PurchoonyColors.brandGreen;
      icon = Icons.cloud_done_outlined;
    } else {
      label = repo.catalogDiagnosticMessage ??
          'Offline demo catalogue (Supabase master table unreachable)';
      bg = PurchoonyColors.warningBg;
      fg = PurchoonyColors.warningInk;
      icon = Icons.cloud_off_outlined;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: fg),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (mode != CatalogSourceMode.loading && !repo.isCatalogLoading)
            TextButton(
              onPressed: () => repo.loadLiveCatalog(reset: true),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 28),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text('Refresh', style: TextStyle(fontSize: 12, color: fg)),
            ),
        ],
      ),
    );
  }
}
