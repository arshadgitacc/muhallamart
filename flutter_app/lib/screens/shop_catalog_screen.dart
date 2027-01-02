import 'dart:async';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'cart_checkout_screen.dart';
import 'multi_cart_screen.dart';
import 'product_details_screen.dart';

enum ProductSortOption {
  recommended,
  priceLowToHigh,
  priceHighToLow,
  nameAToZ,
}

extension ProductSortOptionLabel on ProductSortOption {
  String get label {
    switch (this) {
      case ProductSortOption.recommended:
        return 'Recommended';
      case ProductSortOption.priceLowToHigh:
        return 'Price: Low to High';
      case ProductSortOption.priceHighToLow:
        return 'Price: High to Low';
      case ProductSortOption.nameAToZ:
        return 'Name: A to Z';
    }
  }
}

/// Screen 03 — Redesigned DMart-inspired Shop Catalogue with
/// vertical category rail on the LEFT and products on the RIGHT.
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
  String _searchQuery = '';
  ProductSortOption _selectedSort = ProductSortOption.recommended;
  final TextEditingController _searchController = TextEditingController();
  bool _listening = false;
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() => _searchQuery = value);
    _searchDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length >= 2) {
      _searchDebounce = Timer(const Duration(milliseconds: 350), () {
        widget.repo.searchLiveCatalog(trimmed);
      });
    }
  }

  void _toggleVoiceSearch() {
    setState(() {
      _listening = !_listening;
    });
    if (_listening) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Listening... speak a product name like "Atta" or "Milk".'),
          duration: Duration(seconds: 3),
        ),
      );
      Future.delayed(const Duration(milliseconds: 2200), () {
        if (!mounted) return;
        setState(() {
          _searchQuery = 'Aashirvaad Atta';
          _searchController.text = 'Aashirvaad Atta';
          _listening = false;
        });
      });
    }
  }

  static IconData _categoryIcon(String category) {
    final cat = category.toLowerCase().trim();
    if (cat == 'all' || cat == 'all products') {
      return Icons.grid_view_rounded;
    }
    if (cat.contains('atta') ||
        cat.contains('flour') ||
        cat.contains('rice') ||
        cat.contains('grain') ||
        cat.contains('wheat')) {
      return Icons.grain_rounded;
    }
    if (cat.contains('oil') || cat.contains('ghee')) {
      return Icons.water_drop_outlined;
    }
    if (cat.contains('dal') ||
        cat.contains('pulse') ||
        cat.contains('lentil')) {
      return Icons.spa_outlined;
    }
    if (cat.contains('dairy') ||
        cat.contains('milk') ||
        cat.contains('butter') ||
        cat.contains('paneer') ||
        cat.contains('curd')) {
      return Icons.local_drink_outlined;
    }
    if (cat.contains('spice') ||
        cat.contains('masala') ||
        cat.contains('salt') ||
        cat.contains('sugar')) {
      return Icons.flare_outlined;
    }
    if (cat.contains('snack') ||
        cat.contains('biscuit') ||
        cat.contains('cookie') ||
        cat.contains('bakery') ||
        cat.contains('namkeen')) {
      return Icons.cookie_outlined;
    }
    if (cat.contains('tea') ||
        cat.contains('coffee') ||
        cat.contains('beverage') ||
        cat.contains('drink')) {
      return Icons.coffee_outlined;
    }
    if (cat.contains('fruit') || cat.contains('veg') || cat.contains('fresh')) {
      return Icons.eco_outlined;
    }
    if (cat.contains('clean') ||
        cat.contains('wash') ||
        cat.contains('soap') ||
        cat.contains('detergent')) {
      return Icons.cleaning_services_outlined;
    }
    if (cat.contains('personal') ||
        cat.contains('care') ||
        cat.contains('beauty')) {
      return Icons.face_outlined;
    }
    return Icons.category_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final inventory = widget.repo.inventoryForShop(widget.shop.id);

        // Derive unique sorted categories from shop inventory
        final rawCats = inventory
            .map((i) => i.product.category.trim())
            .where((c) => c.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
        final categories = <String>['All', ...rawCats];

        // Compute item counts per category
        final categoryCounts = <String, int>{
          'All': inventory.length,
        };
        for (final item in inventory) {
          final cat = item.product.category.trim();
          if (cat.isNotEmpty) {
            categoryCounts[cat] = (categoryCounts[cat] ?? 0) + 1;
          }
        }

        // Filter products: 1) by selected category
        var visible = inventory.where((i) {
          if (_selectedCategory == 'All') return true;
          return i.product.category.trim() == _selectedCategory;
        }).toList();

        // Filter products: 2) by search query
        final q = _searchQuery.trim().toLowerCase();
        if (q.isNotEmpty) {
          visible = visible.where((i) {
            return i.product.name.toLowerCase().contains(q) ||
                i.product.brand.toLowerCase().contains(q) ||
                i.product.category.toLowerCase().contains(q) ||
                i.product.searchTags.any((t) => t.toLowerCase().contains(q));
          }).toList();
        }

        // Filter products: 3) by selected sort option
        switch (_selectedSort) {
          case ProductSortOption.recommended:
            // maintain natural inventory order
            break;
          case ProductSortOption.priceLowToHigh:
            visible.sort((a, b) => a.price.compareTo(b.price));
            break;
          case ProductSortOption.priceHighToLow:
            visible.sort((a, b) => b.price.compareTo(a.price));
            break;
          case ProductSortOption.nameAToZ:
            visible.sort((a, b) => a.product.name
                .toLowerCase()
                .compareTo(b.product.name.toLowerCase()));
            break;
        }

        final shopCart = widget.repo.cartForShop(widget.shop.id);
        final itemCount = widget.repo.cartItemCountForShop(widget.shop.id);
        final total = widget.repo.cartTotalForShop(widget.shop.id);
        final totalAllCarts = widget.repo.totalCartItemCount;

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.shop.name,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
                Text(
                  '${widget.shop.walkDistanceLabel} · Min ${formatRupees(widget.shop.minOrderAmount)} · COD',
                  style: const TextStyle(
                    fontSize: 12,
                    color: PurchoonyColors.inkMuted,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
            actions: [
              if (totalAllCarts > 0)
                IconButton(
                  tooltip: 'All shop carts',
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => MultiCartScreen(repo: widget.repo),
                      ),
                    );
                  },
                  icon: Badge(
                    label: Text('$totalAllCarts'),
                    child: const Icon(Icons.shopping_cart_outlined, size: 22),
                  ),
                ),
            ],
          ),
          body: Column(
            children: [
              // Search Bar above category and product area
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: 'Search products by name or brand...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_searchQuery.isNotEmpty)
                          IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          ),
                        IconButton(
                          tooltip: 'Voice search',
                          onPressed: _toggleVoiceSearch,
                          icon: Icon(
                            _listening
                                ? Icons.mic_rounded
                                : Icons.mic_none_rounded,
                            color: _listening
                                ? Colors.red
                                : PurchoonyColors.brandGreen,
                          ),
                        ),
                      ],
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 11),
                  ),
                ),
              ),
              const Divider(height: 1),

              // Two-Panel Shopping Layout: Category Rail on Left, Products on Right
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth >= 600;
                    final sidebarWidth = isWide ? 190.0 : 86.0;

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // LEFT PANEL: Scrollable Category Navigation
                        SizedBox(
                          width: sidebarWidth,
                          child: Container(
                            color: const Color(0xFFF7F8F9),
                            child: ListView.builder(
                              padding: EdgeInsets.zero,
                              itemCount: categories.length,
                              itemBuilder: (context, idx) {
                                final cat = categories[idx];
                                final isSelected = cat == _selectedCategory;
                                final count = categoryCounts[cat] ?? 0;
                                return _CategoryTile(
                                  category: cat,
                                  icon: _categoryIcon(cat),
                                  isSelected: isSelected,
                                  count: count,
                                  isWide: isWide,
                                  onTap: () {
                                    setState(() => _selectedCategory = cat);
                                  },
                                );
                              },
                            ),
                          ),
                        ),
                        // Subtle vertical separator
                        const VerticalDivider(
                          width: 1,
                          thickness: 1,
                          color: PurchoonyColors.hairline,
                        ),

                        // RIGHT PANEL: Category Header + Products List/Grid
                        Expanded(
                          child: Container(
                            color: const Color(0xFFFAFAFA),
                            child: Column(
                              children: [
                                // Header bar with category name, product count & Sort selector
                                Container(
                                  padding:
                                      const EdgeInsets.fromLTRB(14, 10, 12, 10),
                                  color: Colors.white,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _selectedCategory == 'All'
                                                  ? 'All Products'
                                                  : _selectedCategory,
                                              style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800,
                                                color: PurchoonyColors.ink,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 1),
                                            Text(
                                              '${visible.length} item${visible.length == 1 ? '' : 's'}${q.isNotEmpty ? ' matching "$q"' : ''}',
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: PurchoonyColors.inkMuted,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      // Sort dropdown button
                                      PopupMenuButton<ProductSortOption>(
                                        tooltip: 'Sort products',
                                        initialValue: _selectedSort,
                                        onSelected: (opt) {
                                          setState(() => _selectedSort = opt);
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF4F4F5),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(
                                              color: PurchoonyColors.hairline,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.sort_rounded,
                                                size: 16,
                                                color:
                                                    PurchoonyColors.brandGreen,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                _selectedSort ==
                                                        ProductSortOption
                                                            .recommended
                                                    ? 'Sort'
                                                    : _selectedSort.label,
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: PurchoonyColors.ink,
                                                ),
                                              ),
                                              const Icon(
                                                Icons.arrow_drop_down_rounded,
                                                size: 16,
                                                color: PurchoonyColors.inkMuted,
                                              ),
                                            ],
                                          ),
                                        ),
                                        itemBuilder: (context) =>
                                            ProductSortOption.values.map((opt) {
                                          final isChosen = _selectedSort == opt;
                                          return PopupMenuItem<
                                              ProductSortOption>(
                                            value: opt,
                                            child: Row(
                                              children: [
                                                if (isChosen)
                                                  const Icon(
                                                    Icons.check_rounded,
                                                    size: 16,
                                                    color: PurchoonyColors
                                                        .brandGreen,
                                                  )
                                                else
                                                  const SizedBox(width: 16),
                                                const SizedBox(width: 8),
                                                Flexible(
                                                  child: Text(
                                                    opt.label,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight: isChosen
                                                          ? FontWeight.w700
                                                          : FontWeight.w500,
                                                      color: isChosen
                                                          ? PurchoonyColors
                                                              .brandGreen
                                                          : PurchoonyColors.ink,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ],
                                  ),
                                ),
                                const Divider(height: 1),

                                // Products area or Empty State
                                Expanded(
                                  child: visible.isEmpty
                                      ? Center(
                                          child: SingleChildScrollView(
                                            padding: const EdgeInsets.all(20),
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  _categoryIcon(
                                                      _selectedCategory),
                                                  size: 40,
                                                  color:
                                                      PurchoonyColors.inkSubtle,
                                                ),
                                                const SizedBox(height: 10),
                                                Text(
                                                  q.isNotEmpty
                                                      ? 'No products matching "$q"'
                                                      : 'No products in this category',
                                                  textAlign: TextAlign.center,
                                                  style: const TextStyle(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w700,
                                                    color: PurchoonyColors.ink,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  q.isNotEmpty &&
                                                          _selectedCategory !=
                                                              'All'
                                                      ? 'Try searching in All Products or clearing your search query.'
                                                      : 'Check another category or see all available products.',
                                                  textAlign: TextAlign.center,
                                                  style: const TextStyle(
                                                    fontSize: 12.5,
                                                    color: PurchoonyColors
                                                        .inkMuted,
                                                  ),
                                                ),
                                                const SizedBox(height: 14),
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 8,
                                                  alignment:
                                                      WrapAlignment.center,
                                                  children: [
                                                    if (_selectedCategory !=
                                                        'All')
                                                      ElevatedButton(
                                                        onPressed: () {
                                                          setState(() =>
                                                              _selectedCategory =
                                                                  'All');
                                                        },
                                                        child: const Text(
                                                            'All Products'),
                                                      ),
                                                    if (q.isNotEmpty)
                                                      OutlinedButton(
                                                        onPressed: () {
                                                          _searchController
                                                              .clear();
                                                          setState(() =>
                                                              _searchQuery =
                                                                  '');
                                                        },
                                                        child: const Text(
                                                            'Clear Search'),
                                                      ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        )
                                      : ListView.separated(
                                          padding: EdgeInsets.fromLTRB(
                                            10,
                                            10,
                                            10,
                                            itemCount > 0 ? 110 : 24,
                                          ),
                                          itemCount: visible.length +
                                              (widget.repo.hasMoreLiveCatalog &&
                                                      _selectedCategory ==
                                                          'All' &&
                                                      q.isEmpty
                                                  ? 1
                                                  : 0),
                                          separatorBuilder: (_, __) =>
                                              const SizedBox(height: 10),
                                          itemBuilder: (context, idx) {
                                            if (idx >= visible.length) {
                                              return Center(
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.all(12),
                                                  child: TextButton.icon(
                                                    onPressed: widget.repo
                                                            .isCatalogLoading
                                                        ? null
                                                        : () => widget.repo
                                                            .loadMoreLiveCatalog(),
                                                    icon: widget.repo
                                                            .isCatalogLoading
                                                        ? const SizedBox(
                                                            width: 14,
                                                            height: 14,
                                                            child:
                                                                CircularProgressIndicator(
                                                              strokeWidth: 2,
                                                            ),
                                                          )
                                                        : const Icon(
                                                            Icons
                                                                .expand_more_rounded,
                                                            size: 18,
                                                          ),
                                                    label: Text(
                                                      widget.repo
                                                              .isCatalogLoading
                                                          ? 'Loading catalogue...'
                                                          : 'Load more master products',
                                                    ),
                                                  ),
                                                ),
                                              );
                                            }
                                            final item = visible[idx];
                                            final qty =
                                                shopCart[item.product.id] ?? 0;
                                            return _CatalogRow(
                                              item: item,
                                              quantity: qty,
                                              onTap: () {
                                                Navigator.of(context).push(
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        ProductDetailsScreen(
                                                      repo: widget.repo,
                                                      shop: widget.shop,
                                                      item: item,
                                                    ),
                                                  ),
                                                );
                                              },
                                              onChangeQty: (next) =>
                                                  widget.repo.setCartQuantity(
                                                widget.shop.id,
                                                item.product.id,
                                                next,
                                              ),
                                            );
                                          },
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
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
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Text(
                                'Cash on Delivery',
                                style: TextStyle(
                                  color: Color(0xFFD1FAE5),
                                  fontSize: 12,
                                ),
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

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.icon,
    required this.isSelected,
    required this.count,
    required this.isWide,
    required this.onTap,
  });

  final String category;
  final IconData icon;
  final bool isSelected;
  final int count;
  final bool isWide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (isWide) {
      // Roomy tablet / desktop layout with horizontal text
      return InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : const Color(0xFFF7F8F9),
            border: Border(
              left: BorderSide(
                color: isSelected
                    ? PurchoonyColors.brandGreen
                    : Colors.transparent,
                width: 4,
              ),
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: isSelected
                    ? PurchoonyColors.brandGreen
                    : PurchoonyColors.inkMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  category == 'All' ? 'All Products' : category,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: isSelected
                        ? PurchoonyColors.brandGreen
                        : PurchoonyColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected
                      ? PurchoonyColors.brandGreenSoft
                      : const Color(0xFFE4E4E7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isSelected
                        ? PurchoonyColors.brandGreen
                        : PurchoonyColors.inkMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Compact mobile navigation rail
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : const Color(0xFFF7F8F9),
          border: Border(
            left: BorderSide(
              color:
                  isSelected ? PurchoonyColors.brandGreen : Colors.transparent,
              width: 3.5,
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 22,
              color: isSelected
                  ? PurchoonyColors.brandGreen
                  : PurchoonyColors.inkMuted,
            ),
            const SizedBox(height: 4),
            Text(
              category == 'All' ? 'All' : category,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected
                    ? PurchoonyColors.brandGreen
                    : PurchoonyColors.ink,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: isSelected
                    ? PurchoonyColors.brandGreenSoft
                    : const Color(0xFFE4E4E7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: isSelected
                      ? PurchoonyColors.brandGreen
                      : PurchoonyColors.inkMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CatalogRow extends StatelessWidget {
  const _CatalogRow({
    required this.item,
    required this.quantity,
    required this.onChangeQty,
    this.onTap,
  });

  final ShopInventoryItem item;
  final int quantity;
  final ValueChanged<int> onChangeQty;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final stocked = item.isStocked;
    final hasDiscount = item.product.mrp > item.price;
    final discountPercent = item.product.mrp > 0
        ? (((item.product.mrp - item.price) / item.product.mrp) * 100).round()
        : 0;

    return Card(
      color: stocked ? Colors.white : const Color(0xFFF9F9FA),
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: PurchoonyColors.hairline),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Product thumbnail with veg indicator
              Stack(
                children: [
                  ProductThumbnail(
                    name: item.product.name,
                    imageUrl: item.product.primaryImageUrl,
                    size: 68,
                    borderRadius: 10,
                    dimmed: !stocked,
                  ),
                  if (item.product.isVeg)
                    Positioned(
                      top: 3,
                      left: 3,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(2),
                          border: Border.all(
                            color: const Color(0xFF16A34A),
                            width: 1.2,
                          ),
                        ),
                        child: Center(
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: Color(0xFF16A34A),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 10),

              // Product details & pricing
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (item.product.brand.trim().isNotEmpty) ...[
                      Text(
                        item.product.brand.trim().toUpperCase(),
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: PurchoonyColors.inkMuted,
                          letterSpacing: 0.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 1),
                    ],
                    Text(
                      item.product.name,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: stocked
                            ? PurchoonyColors.ink
                            : PurchoonyColors.inkMuted,
                        height: 1.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (item.product.packSize.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.product.packSize.trim(),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: PurchoonyColors.inkMuted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),

                    // Price & Action Button Row
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      runSpacing: 4,
                      children: [
                        // Selling price and MRP
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              formatRupees(item.price),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: stocked
                                    ? PurchoonyColors.brandGreen
                                    : PurchoonyColors.inkMuted,
                              ),
                            ),
                            if (hasDiscount)
                              Row(
                                children: [
                                  Text(
                                    formatRupees(item.product.mrp),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      decoration: TextDecoration.lineThrough,
                                      color: PurchoonyColors.inkMuted,
                                    ),
                                  ),
                                  if (discountPercent > 0) ...[
                                    const SizedBox(width: 4),
                                    Text(
                                      '$discountPercent% off',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: PurchoonyColors.brandGreen,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                          ],
                        ),

                        // Action button
                        if (!stocked)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE4E4E7),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Out of stock',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: PurchoonyColors.inkMuted,
                              ),
                            ),
                          )
                        else if (quantity == 0)
                          OutlinedButton(
                            onPressed: () => onChangeQty(1),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(64, 32),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              side: const BorderSide(
                                color: PurchoonyColors.brandGreen,
                                width: 1.4,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: const Text(
                              'Add',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        else
                          Container(
                            height: 32,
                            decoration: BoxDecoration(
                              color: PurchoonyColors.brandGreen,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Decrease quantity',
                                  onPressed: () => onChangeQty(quantity - 1),
                                  icon: const Icon(
                                    Icons.remove,
                                    color: Colors.white,
                                    size: 15,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 28,
                                    minHeight: 32,
                                  ),
                                  padding: EdgeInsets.zero,
                                ),
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 5),
                                  child: Text(
                                    '$quantity',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Increase quantity',
                                  onPressed: () => onChangeQty(quantity + 1),
                                  icon: const Icon(
                                    Icons.add,
                                    color: Colors.white,
                                    size: 15,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 28,
                                    minHeight: 32,
                                  ),
                                  padding: EdgeInsets.zero,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
