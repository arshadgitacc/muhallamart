import 'dart:async';

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/category_visuals.dart';
import '../widgets/common_widgets.dart';
import 'cart_checkout_screen.dart';
import 'multi_cart_screen.dart';
import 'product_details_screen.dart';
import 'shop_photos_screen.dart';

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

/// Screen 03 — Shop Catalog & Basket (DMart Category Sidebar + Product Catalogue + Voice Search Fix)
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
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'All';
  ProductSortOption _sortOption = ProductSortOption.recommended;
  bool _listening = false;
  final SpeechToText _speech = SpeechToText();

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      final text = _searchController.text;
      if (text != _searchQuery) {
        setState(() {
          _searchQuery = text;
        });
      }
    });
  }

  @override
  void dispose() {
    if (_speech.isListening) {
      unawaited(_speech.cancel());
    }
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _toggleVoiceSearch() async {
    if (_speech.isListening) {
      await _speech.stop();
      if (mounted) {
        setState(() => _listening = false);
      }
      return;
    }

    try {
      final available = await _speech.initialize(
        onStatus: (status) {
          if (!mounted) return;
          final listening = status == SpeechToText.listeningStatus;
          if (_listening != listening) {
            setState(() => _listening = listening);
          }
        },
        onError: (error) {
          if (!mounted) return;
          setState(() => _listening = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text('Speech recognition failed: ${error.errorMsg}')),
          );
        },
      );

      if (!mounted) return;
      if (!available) {
        setState(() => _listening = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Speech recognition is unavailable. Check microphone permission and device speech settings.',
            ),
          ),
        );
        return;
      }

      setState(() => _listening = true);
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          listenMode: ListenMode.search,
          cancelOnError: true,
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 4),
        ),
        onResult: (result) {
          if (!mounted) return;
          final words = result.recognizedWords.trim();
          if (words.isNotEmpty) {
            _searchController.value = TextEditingValue(
              text: words,
              selection: TextSelection.collapsed(offset: words.length),
            );
          }
          if (result.finalResult && _listening) {
            setState(() => _listening = false);
          }
        },
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _listening = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to start voice search: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final inventory = widget.repo.inventoryForShop(widget.shop.id);

        // Derive unique categories dynamically
        final rawCategories = <String>{};
        for (final item in inventory) {
          final cat = item.product.category.trim();
          if (cat.isNotEmpty) {
            rawCategories.add(cat);
          }
        }
        final sortedCats = rawCategories.toList()..sort();
        final categories = ['All', ...sortedCats];

        if (!categories.contains(_selectedCategory)) {
          _selectedCategory = 'All';
        }

        // Filter inventory by category
        var filtered = inventory.where((item) {
          if (_selectedCategory != 'All') {
            if (item.product.category.trim().toLowerCase() !=
                _selectedCategory.toLowerCase()) {
              return false;
            }
          }
          if (_searchQuery.trim().isNotEmpty) {
            final q = _searchQuery.trim().toLowerCase();
            final nameMatch = item.product.name.toLowerCase().contains(q);
            final brandMatch = item.product.brand.toLowerCase().contains(q);
            final catMatch = item.product.category.toLowerCase().contains(q);
            final tagMatch =
                item.product.searchTags.any((t) => t.toLowerCase().contains(q));
            if (!nameMatch && !brandMatch && !catMatch && !tagMatch) {
              return false;
            }
          }
          return true;
        }).toList();

        // Sort items
        switch (_sortOption) {
          case ProductSortOption.recommended:
            filtered.sort((a, b) {
              if (a.isStocked != b.isStocked) {
                return a.isStocked ? -1 : 1;
              }
              return a.product.name.compareTo(b.product.name);
            });
            break;
          case ProductSortOption.priceLowToHigh:
            filtered.sort((a, b) {
              final cmp = a.price.compareTo(b.price);
              if (cmp != 0) return cmp;
              return a.product.name.compareTo(b.product.name);
            });
            break;
          case ProductSortOption.priceHighToLow:
            filtered.sort((a, b) {
              final cmp = b.price.compareTo(a.price);
              if (cmp != 0) return cmp;
              return a.product.name.compareTo(b.product.name);
            });
            break;
          case ProductSortOption.nameAToZ:
            filtered.sort((a, b) => a.product.name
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.shop.name,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    GestureDetector(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ShopPhotosScreen(shop: widget.shop),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F2),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFE4E4E7)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.photo_library_outlined,
                                size: 13, color: PurchoonyColors.brandGreen),
                            SizedBox(width: 4),
                            Text('Photos',
                                style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: PurchoonyColors.brandGreen)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  '${widget.shop.walkDistanceLabel} · Min ${formatRupees(widget.shop.minOrderAmount)} · COD',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PurchoonyColors.inkMuted,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'My Carts',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => MultiCartScreen(repo: widget.repo),
                    ),
                  );
                },
                icon: Badge(
                  isLabelVisible: totalAllCarts > 0,
                  label: Text('$totalAllCarts'),
                  child: const Icon(Icons.shopping_bag_outlined),
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              // Search bar and a dedicated voice-search button.
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                color: Colors.white,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'Search products in ${widget.shop.name}...',
                          prefixIcon: const Icon(Icons.search,
                              color: PurchoonyColors.inkMuted),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: _searchController.clear,
                                  tooltip: 'Clear search',
                                )
                              : null,
                          filled: true,
                          fillColor: const Color(0xFFF4F4F5),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      constraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: _listening
                            ? PurchoonyColors.warningBg
                            : PurchoonyColors.brandGreenSoft,
                      ),
                      icon: Icon(
                        _listening
                            ? Icons.stop_rounded
                            : Icons.mic_none_rounded,
                        color: _listening
                            ? PurchoonyColors.danger
                            : PurchoonyColors.brandGreen,
                      ),
                      onPressed: _toggleVoiceSearch,
                      tooltip:
                          _listening ? 'Stop voice search' : 'Search by voice',
                    ),
                  ],
                ),
              ),
              if (_listening)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Listening… Speak a product name.',
                      style: TextStyle(
                        color: PurchoonyColors.brandGreen,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),

              // Split View Layout: Left Category Panel & Right Product Catalogue
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Left Category Panel (Responsive: 86dp on mobile, 190dp on tablet/desktop)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = MediaQuery.of(context).size.width >= 600;
                        final panelWidth = isWide ? 190.0 : 86.0;

                        return Container(
                          width: panelWidth,
                          decoration: const BoxDecoration(
                            color: Color(0xFFF8F9F8),
                            border: Border(
                              right:
                                  BorderSide(color: PurchoonyColors.hairline),
                            ),
                          ),
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            itemCount: categories.length,
                            itemBuilder: (context, index) {
                              final cat = categories[index];
                              final isSelected = _selectedCategory == cat;
                              final count = cat == 'All'
                                  ? inventory.length
                                  : inventory
                                      .where((i) =>
                                          i.product.category
                                              .trim()
                                              .toLowerCase() ==
                                          cat.toLowerCase())
                                      .length;

                              if (!isWide) {
                                // Compact vertical tile for narrow mobile
                                return InkWell(
                                  onTap: () =>
                                      setState(() => _selectedCategory = cat),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 10, horizontal: 4),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? Colors.white
                                          : Colors.transparent,
                                      border: Border(
                                        left: BorderSide(
                                          color: isSelected
                                              ? PurchoonyColors.brandGreen
                                              : Colors.transparent,
                                          width: 3.5,
                                        ),
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CategoryVisualBadge(
                                          categoryName: cat,
                                          size: 40,
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          cat,
                                          maxLines: 2,
                                          textAlign: TextAlign.center,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: isSelected
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            color: isSelected
                                                ? PurchoonyColors.brandGreen
                                                : PurchoonyColors.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '$count',
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: PurchoonyColors.inkMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }

                              // Wider tile for tablets / desktops
                              return InkWell(
                                onTap: () =>
                                    setState(() => _selectedCategory = cat),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? Colors.white
                                        : Colors.transparent,
                                    border: Border(
                                      left: BorderSide(
                                        color: isSelected
                                            ? PurchoonyColors.brandGreen
                                            : Colors.transparent,
                                        width: 3.5,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      CategoryVisualBadge(
                                        categoryName: cat,
                                        size: 34,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              cat,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: isSelected
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                                color: isSelected
                                                    ? PurchoonyColors.brandGreen
                                                    : PurchoonyColors.ink,
                                              ),
                                            ),
                                            Text(
                                              '$count items',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: PurchoonyColors.inkMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),

                    // Right Product Catalogue Area
                    Expanded(
                      child: Column(
                        children: [
                          // Category Header & Sort Popup
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 10),
                            decoration: const BoxDecoration(
                              color: Color(0xFFFBFBFB),
                              border: Border(
                                bottom:
                                    BorderSide(color: PurchoonyColors.hairline),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    _selectedCategory == 'All'
                                        ? 'All Products (${filtered.length})'
                                        : '$_selectedCategory (${filtered.length})',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: PurchoonyColors.ink,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                PopupMenuButton<ProductSortOption>(
                                  initialValue: _sortOption,
                                  onSelected: (opt) =>
                                      setState(() => _sortOption = opt),
                                  itemBuilder: (context) =>
                                      ProductSortOption.values
                                          .map((opt) => PopupMenuItem(
                                                value: opt,
                                                child: Text(opt.label),
                                              ))
                                          .toList(),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                          color: PurchoonyColors.hairline),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.sort_rounded,
                                            size: 15,
                                            color: PurchoonyColors.brandGreen),
                                        const SizedBox(width: 4),
                                        Text(
                                          _sortOption.label,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Product List or Empty State
                          Expanded(
                            child: filtered.isEmpty
                                ? Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(Icons.search_off_rounded,
                                              size: 48,
                                              color: PurchoonyColors.inkMuted),
                                          const SizedBox(height: 12),
                                          const Text(
                                            'No products found',
                                            style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w700),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            _searchQuery.isNotEmpty
                                                ? 'No matching items for "$_searchQuery"'
                                                : 'No items in this category.',
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                                fontSize: 13,
                                                color:
                                                    PurchoonyColors.inkMuted),
                                          ),
                                          const SizedBox(height: 16),
                                          if (_selectedCategory != 'All' ||
                                              _searchQuery.isNotEmpty)
                                            ElevatedButton(
                                              onPressed: () {
                                                _searchController.clear();
                                                setState(() {
                                                  _searchQuery = '';
                                                  _selectedCategory = 'All';
                                                });
                                              },
                                              child: const Text(
                                                  'Search in All Products'),
                                            ),
                                        ],
                                      ),
                                    ),
                                  )
                                : ListView.separated(
                                    padding: const EdgeInsets.all(12),
                                    itemCount: filtered.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 8),
                                    itemBuilder: (context, index) {
                                      final item = filtered[index];
                                      final qty =
                                          shopCart[item.product.id] ?? 0;
                                      return _CatalogRow(
                                        item: item,
                                        quantity: qty,
                                        onTapCard: () {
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
                                        onChangeQty: (newQty) {
                                          widget.repo.setCartQuantity(
                                            widget.shop.id,
                                            item.product.id,
                                            newQty,
                                          );
                                        },
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Persistent Checkout Bar at Bottom if Cart has Items
              if (itemCount > 0)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black12,
                        blurRadius: 8,
                        offset: Offset(0, -2),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    child: Row(
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$itemCount items · ${formatRupees(total)}',
                              style: const TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w800),
                            ),
                            const Text(
                              'Cash on Delivery',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  color: PurchoonyColors.brandGreen,
                                  fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        const Spacer(),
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
                          child: const Text('Order Review'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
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
    required this.onTapCard,
    required this.onChangeQty,
  });

  final ShopInventoryItem item;
  final int quantity;
  final VoidCallback onTapCard;
  final ValueChanged<int> onChangeQty;

  @override
  Widget build(BuildContext context) {
    final stocked = item.isStocked;
    final hasDiscount = item.product.mrp > item.price;
    final discountPercent = hasDiscount
        ? (((item.product.mrp - item.price) / item.product.mrp) * 100).round()
        : 0;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: PurchoonyColors.hairline),
      ),
      child: InkWell(
        onTap: onTapCard,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Product Thumbnail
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
                      top: 4,
                      left: 4,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                              color: PurchoonyColors.brandGreen, width: 1),
                        ),
                        child: const Icon(Icons.circle,
                            size: 8, color: PurchoonyColors.brandGreen),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),

              // Product Info & Price
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.product.brand.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: PurchoonyColors.inkMuted,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.product.name,
                      style: TextStyle(
                        fontSize: 14,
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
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

                        // Action Button or Stepper
                        if (!stocked)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 3),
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
                                  width: 1.4),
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
                                  icon: const Icon(Icons.remove,
                                      color: Colors.white, size: 15),
                                  constraints: const BoxConstraints(
                                      minWidth: 28, minHeight: 32),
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
                                  icon: const Icon(Icons.add,
                                      color: Colors.white, size: 15),
                                  constraints: const BoxConstraints(
                                      minWidth: 28, minHeight: 32),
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
