import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'cart_checkout_screen.dart';

class _GalleryItem {
  const _GalleryItem({
    required this.url,
    this.altText,
    this.isPrimary = false,
  });

  final String url;
  final String? altText;
  final bool isPrimary;
}

/// Screen — Customer Product Details Screen with Multi-Image Gallery
/// Displays rich product information, multi-image gallery with pinch-to-zoom,
/// shop-specific pricing, and stock status.
class ProductDetailsScreen extends StatefulWidget {
  const ProductDetailsScreen({
    super.key,
    required this.repo,
    required this.shop,
    required this.item,
  });

  final PurchoonyRepository repo;
  final KiranaShop shop;
  final ShopInventoryItem item;

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  int _selectedImageIndex = 0;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  List<_GalleryItem> _resolveGalleryItems(MasterProduct product) {
    final result = <_GalleryItem>[];
    final seenUrls = <String>{};

    final ordered = product.orderedImages;
    if (ordered.isNotEmpty) {
      // 1. Identify primary image if one exists with valid network URL
      MasterProductImage? primary;
      for (final img in ordered) {
        if (img.isPrimary && img.networkUrl != null) {
          primary = img;
          break;
        }
      }
      if (primary == null) {
        for (final img in ordered) {
          if (img.networkUrl != null) {
            primary = img;
            break;
          }
        }
      }

      if (primary != null && primary.networkUrl != null) {
        seenUrls.add(primary.networkUrl!);
        result.add(_GalleryItem(
          url: primary.networkUrl!,
          altText: primary.altText,
          isPrimary: true,
        ));
      }

      // 2. Add remaining images respecting deterministic display order
      for (final img in ordered) {
        final url = img.networkUrl;
        if (url != null && seenUrls.add(url)) {
          result.add(_GalleryItem(
            url: url,
            altText: img.altText,
            isPrimary: false,
          ));
        }
      }
    }

    // 3. Fallback to legacy single imageUrl if no gallery records resolved
    if (result.isEmpty) {
      final legacyUrl = MasterProduct.sanitizeImageUrl(product.imageUrl);
      if (legacyUrl != null) {
        result.add(_GalleryItem(
          url: legacyUrl,
          altText: product.name,
          isPrimary: true,
        ));
      }
    }

    return result;
  }

  void _openFullScreenViewer(
    BuildContext context,
    List<_GalleryItem> items,
    int initialIndex,
    String productName,
  ) {
    if (items.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FullScreenImageViewer(
          items: items,
          initialIndex: initialIndex,
          productName: productName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        // Find latest inventory state for this shop and product
        final currentInventory = widget.repo.inventoryForShop(widget.shop.id);
        final liveItem = currentInventory.firstWhere(
          (i) => i.product.id == widget.item.product.id,
          orElse: () => widget.item,
        );
        final product = liveItem.product;
        final isStocked = liveItem.isStocked;
        final cartQty =
            widget.repo.cartForShop(widget.shop.id)[product.id] ?? 0;
        final shopCartItemCount =
            widget.repo.cartItemCountForShop(widget.shop.id);
        final shopCartTotal = widget.repo.cartTotalForShop(widget.shop.id);

        final galleryItems = _resolveGalleryItems(product);
        if (_selectedImageIndex >= galleryItems.length &&
            galleryItems.isNotEmpty) {
          _selectedImageIndex = 0;
        }

        final hasDiscount = product.mrp > liveItem.price;
        final discountAmount = product.mrp - liveItem.price;
        final discountPercent = product.mrp > 0
            ? ((discountAmount / product.mrp) * 100).round()
            : 0;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              product.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            actions: [
              if (shopCartItemCount > 0)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: TextButton.icon(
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
                    icon: Badge(
                      label: Text('$shopCartItemCount'),
                      child: const Icon(Icons.shopping_bag_outlined, size: 20),
                    ),
                    label: Text(
                      formatRupees(shopCartTotal),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
            children: [
              // Hero Product Image / Gallery Container
              Container(
                height: 250,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F9FA),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: PurchoonyColors.hairline),
                ),
                child: Stack(
                  children: [
                    // Main image display
                    if (galleryItems.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: _buildLocalFallbackImage(product.name),
                        ),
                      )
                    else if (galleryItems.length == 1)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _openFullScreenViewer(
                          context,
                          galleryItems,
                          0,
                          product.name,
                        ),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Image.network(
                              galleryItems.first.url,
                              fit: BoxFit.contain,
                              loadingBuilder: (_, child, progress) {
                                if (progress == null) return child;
                                return const Center(
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                );
                              },
                              errorBuilder: (_, __, ___) =>
                                  _buildLocalFallbackImage(product.name),
                            ),
                          ),
                        ),
                      )
                    else
                      PageView.builder(
                        controller: _pageController,
                        itemCount: galleryItems.length,
                        onPageChanged: (idx) {
                          setState(() => _selectedImageIndex = idx);
                        },
                        itemBuilder: (ctx, idx) {
                          final item = galleryItems[idx];
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _openFullScreenViewer(
                              context,
                              galleryItems,
                              idx,
                              product.name,
                            ),
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Image.network(
                                  item.url,
                                  fit: BoxFit.contain,
                                  loadingBuilder: (_, child, progress) {
                                    if (progress == null) return child;
                                    return const Center(
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    );
                                  },
                                  errorBuilder: (_, __, ___) =>
                                      _buildLocalFallbackImage(product.name),
                                ),
                              ),
                            ),
                          );
                        },
                      ),

                    // Multi-image position badge ("1 of 4")
                    if (galleryItems.length > 1)
                      Positioned(
                        bottom: isStocked ? 12 : 44,
                        right: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xCC18181B),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${_selectedImageIndex + 1} of ${galleryItems.length}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),

                    // Veg / Non-Veg badge
                    Positioned(
                      top: 14,
                      left: 14,
                      child: _VegIndicator(isVeg: product.isVeg),
                    ),

                    // Promotional Badge if available
                    if (product.badge != null &&
                        product.badge!.trim().isNotEmpty)
                      Positioned(
                        top: 14,
                        right: 14,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: PurchoonyColors.brandGreen,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            product.badge!.trim().toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),

                    // Not stocked overlay banner
                    if (!isStocked)
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: const BoxDecoration(
                            color: Color(0xCC71717A),
                            borderRadius: BorderRadius.vertical(
                                bottom: Radius.circular(15)),
                          ),
                          child: const Text(
                            'Not stocked at this kirana store',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Thumbnail strip when multiple images are available
              if (galleryItems.length > 1) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 56,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: galleryItems.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (ctx, idx) {
                      final selected = idx == _selectedImageIndex;
                      final gItem = galleryItems[idx];
                      return GestureDetector(
                        onTap: () {
                          _pageController.animateToPage(
                            idx,
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeInOut,
                          );
                          setState(() => _selectedImageIndex = idx);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8F9FA),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? PurchoonyColors.brandGreen
                                  : PurchoonyColors.hairline,
                              width: selected ? 2.0 : 1.0,
                            ),
                            boxShadow: selected
                                ? [
                                    BoxShadow(
                                      color: PurchoonyColors.brandGreen
                                          .withValues(alpha: 0.2),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    ),
                                  ]
                                : null,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Image.network(
                              gItem.url,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) =>
                                  _buildLocalFallbackImage(product.name,
                                      size: 24),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // Brand & Category
              Row(
                children: [
                  if (product.brand.trim().isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE4E4E7),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        product.brand.trim(),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: PurchoonyColors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (product.category.trim().isNotEmpty)
                    Text(
                      product.category.trim(),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: PurchoonyColors.inkMuted,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),

              // Product Name and Pack Size
              Text(
                product.name,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: PurchoonyColors.ink,
                ),
              ),
              if (product.packSize.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  product.packSize,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: PurchoonyColors.inkMuted,
                  ),
                ),
              ],

              // Tagline (if meaningful)
              if (product.tagline != null &&
                  product.tagline!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  product.tagline!.trim(),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontStyle: FontStyle.italic,
                    color: PurchoonyColors.inkMuted,
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // Shop Pricing & MRP Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            formatRupees(liveItem.price),
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: PurchoonyColors.brandGreen,
                            ),
                          ),
                          if (hasDiscount) ...[
                            const SizedBox(width: 10),
                            Text(
                              formatRupees(product.mrp),
                              style: const TextStyle(
                                fontSize: 16,
                                decoration: TextDecoration.lineThrough,
                                color: PurchoonyColors.inkMuted,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: PurchoonyColors.brandGreenSoft,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '${formatRupees(discountAmount)} OFF ($discountPercent%)',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: PurchoonyColors.brandGreen,
                                ),
                              ),
                            ),
                          ] else if (product.mrp > 0) ...[
                            const SizedBox(width: 10),
                            Text(
                              'MRP ${formatRupees(product.mrp)}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: PurchoonyColors.inkMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'All taxes included · Pay by Cash on Delivery at your doorstep',
                        style: TextStyle(
                            fontSize: 12, color: PurchoonyColors.inkMuted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Selected Shop Context & Live Availability Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isStocked
                                ? Icons.check_circle_rounded
                                : Icons.info_outline_rounded,
                            size: 20,
                            color: isStocked
                                ? PurchoonyColors.brandGreen
                                : const Color(0xFFDC2626),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isStocked
                                  ? 'In Stock for Delivery'
                                  : 'Currently Unavailable',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: isStocked
                                    ? PurchoonyColors.brandGreen
                                    : const Color(0xFFDC2626),
                              ),
                            ),
                          ),
                          if (liveItem.isLowStock && isStocked)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'Low Stock',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF92400E),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const Divider(height: 20),
                      const Text(
                        'Selling Kirana Store',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: PurchoonyColors.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.shop.name,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${widget.shop.streetLandmark}, ${widget.shop.areaColony} · ${widget.shop.walkDistanceLabel}',
                        style: const TextStyle(
                            fontSize: 12.5, color: PurchoonyColors.inkMuted),
                      ),
                    ],
                  ),
                ),
              ),

              // Product Description
              if (product.contents.trim().isNotEmpty &&
                  product.contents.trim() != product.tagline?.trim()) ...[
                const SizedBox(height: 16),
                const Text(
                  'Product Description',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      product.contents.trim(),
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: PurchoonyColors.ink,
                      ),
                    ),
                  ),
                ),
              ],

              // Ingredients
              if (product.ingredients != null &&
                  product.ingredients!.trim().isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Key Ingredients',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      product.ingredients!.trim(),
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        color: PurchoonyColors.ink,
                      ),
                    ),
                  ),
                ),
              ],

              // Product Specifications / Barcode / SKU
              if (_hasProductSpecifications(product)) ...[
                const SizedBox(height: 16),
                const Text(
                  'Product Specifications',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    child: Column(
                      children: [
                        if (product.packSize.trim().isNotEmpty)
                          _SpecRow(
                              label: 'Net Quantity',
                              value: product.packSize.trim()),
                        if (product.netWeightValue != null &&
                            product.netWeightUnit != null)
                          _SpecRow(
                            label: 'Net Weight',
                            value:
                                '${product.netWeightValue} ${product.netWeightUnit}',
                          ),
                        if (product.barcode != null &&
                            product.barcode!.trim().isNotEmpty)
                          _SpecRow(
                              label: 'EAN Barcode',
                              value: product.barcode!.trim()),
                        if (product.sku != null &&
                            product.sku!.trim().isNotEmpty)
                          _SpecRow(
                              label: 'SKU Code', value: product.sku!.trim()),
                        _SpecRow(
                          label: 'Dietary Preference',
                          value:
                              product.isVeg ? 'Vegetarian' : 'Non-Vegetarian',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          bottomSheet: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: PurchoonyColors.hairline)),
              boxShadow: [
                BoxShadow(
                  color: Color(0x0F000000),
                  blurRadius: 10,
                  offset: Offset(0, -3),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: isStocked
                  ? Row(
                      children: [
                        if (cartQty == 0) ...[
                          Expanded(
                            child: SizedBox(
                              height: 48,
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  widget.repo.setCartQuantity(
                                    widget.shop.id,
                                    product.id,
                                    1,
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Added ${product.name} to ${widget.shop.name} cart',
                                      ),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: PurchoonyColors.brandGreen,
                                  foregroundColor: Colors.white,
                                ),
                                icon: const Icon(
                                  Icons.add_shopping_cart_rounded,
                                  size: 20,
                                ),
                                label: Text(
                                  'Add to ${widget.shop.name} Cart · ${formatRupees(liveItem.price)}',
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ] else ...[
                          Container(
                            decoration: BoxDecoration(
                              color: PurchoonyColors.brandGreen,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Decrease quantity',
                                  onPressed: () {
                                    widget.repo.setCartQuantity(
                                      widget.shop.id,
                                      product.id,
                                      cartQty - 1,
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.remove,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                  constraints: const BoxConstraints(
                                      minWidth: 42, minHeight: 46),
                                ),
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  child: Text(
                                    '$cartQty in cart',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Increase quantity',
                                  onPressed: () {
                                    widget.repo.setCartQuantity(
                                      widget.shop.id,
                                      product.id,
                                      cartQty + 1,
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.add,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                  constraints: const BoxConstraints(
                                      minWidth: 42, minHeight: 46),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: SizedBox(
                              height: 48,
                              child: OutlinedButton(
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
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(
                                    color: PurchoonyColors.brandGreen,
                                    width: 1.6,
                                  ),
                                  foregroundColor: PurchoonyColors.brandGreen,
                                ),
                                child: Text(
                                  'View Cart (${formatRupees(shopCartTotal)})',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    )
                  : SizedBox(
                      height: 48,
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: null,
                        style: ElevatedButton.styleFrom(
                          disabledBackgroundColor: const Color(0xFFE4E4E7),
                          disabledForegroundColor: PurchoonyColors.inkMuted,
                        ),
                        child: const Text(
                          'Unavailable at this Kirana Store',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLocalFallbackImage(String productName, {double size = 72}) {
    final assetPath = productAssetForName(productName);
    if (assetPath != null) {
      return Image.asset(
        assetPath,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Icon(
          Icons.inventory_2_outlined,
          size: size,
          color: PurchoonyColors.inkSubtle,
        ),
      );
    }
    return Icon(
      Icons.inventory_2_outlined,
      size: size,
      color: PurchoonyColors.inkSubtle,
    );
  }

  bool _hasProductSpecifications(MasterProduct product) {
    return product.packSize.trim().isNotEmpty ||
        (product.netWeightValue != null && product.netWeightUnit != null) ||
        (product.barcode != null && product.barcode!.trim().isNotEmpty) ||
        (product.sku != null && product.sku!.trim().isNotEmpty);
  }
}

/// Full-screen interactive image viewer with pinch-to-zoom and swipe
class FullScreenImageViewer extends StatefulWidget {
  const FullScreenImageViewer({
    super.key,
    required this.items,
    this.initialIndex = 0,
    required this.productName,
  });

  final List<_GalleryItem> items;
  final int initialIndex;
  final String productName;

  @override
  State<FullScreenImageViewer> createState() => _FullScreenImageViewerState();
}

class _FullScreenImageViewerState extends State<FullScreenImageViewer> {
  late int _currentIndex;
  late final PageController _controller;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _controller = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          widget.items.length > 1
              ? '${_currentIndex + 1} of ${widget.items.length}'
              : widget.productName,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close_rounded, color: Colors.white),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.items.length,
        onPageChanged: (idx) => setState(() => _currentIndex = idx),
        itemBuilder: (context, idx) {
          final item = widget.items[idx];
          return Center(
            child: InteractiveViewer(
              minScale: 1.0,
              maxScale: 4.0,
              clipBehavior: Clip.none,
              child: Image.network(
                item.url,
                fit: BoxFit.contain,
                loadingBuilder: (_, child, progress) {
                  if (progress == null) return child;
                  return const Center(
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  );
                },
                errorBuilder: (_, __, ___) => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.broken_image_outlined,
                        size: 64,
                        color: Colors.white54,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        item.altText ?? widget.productName,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 13),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _VegIndicator extends StatelessWidget {
  const _VegIndicator({required this.isVeg});

  final bool isVeg;

  @override
  Widget build(BuildContext context) {
    final color = isVeg ? const Color(0xFF16A34A) : const Color(0xFFB91C1C);
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color, width: 1.8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Center(
        child: Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

class _SpecRow extends StatelessWidget {
  const _SpecRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(
                  fontSize: 13, color: PurchoonyColors.inkMuted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style:
                  const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
