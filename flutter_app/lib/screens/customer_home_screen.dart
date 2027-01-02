import 'dart:async';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/category_visuals.dart';
import '../widgets/common_widgets.dart';
import 'map_location_picker_screen.dart';
import 'multi_cart_screen.dart';
import 'product_details_screen.dart';
import 'shop_catalog_screen.dart';

/// Screen 02 — DMart-Inspired Premium Customer Home Screen
class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({
    super.key,
    required this.repo,
  });

  final PurchoonyRepository repo;

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  final SpeechToText _speech = SpeechToText();
  String _searchQuery = '';
  bool _listening = false;
  int _bannerIndex = 0;
  late final Timer _bannerTimer;

  final List<Map<String, String>> _promoBanners = [
    {
      'title': 'Fresh Groceries Daily',
      'subtitle':
          'Direct from neighbourhood kirana stores to your doorstep in 15 mins.',
      'badge': '15 MIN DELIVERY',
      'image': 'assets/products/oil.jpg',
    },
    {
      'title': 'Pure Dairy & Bakery',
      'subtitle': 'Fresh milk, butter, paneer and daily bread at best prices.',
      'badge': 'DAILY ESSENTIALS',
      'image': 'assets/products/butter.jpg',
    },
    {
      'title': 'Atta, Rice & Dals',
      'subtitle': 'Top quality grains and pulses from trusted local shops.',
      'badge': 'BEST QUALITY',
      'image': 'assets/products/rice.jpg',
    },
  ];

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      final text = _searchController.text;
      if (text != _searchQuery) {
        setState(() => _searchQuery = text);
      }
    });
    _bannerTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (!mounted) return;
      setState(() {
        _bannerIndex = (_bannerIndex + 1) % _promoBanners.length;
      });
    });
  }

  @override
  void dispose() {
    if (_speech.isListening) {
      unawaited(_speech.cancel());
    }
    _searchController.dispose();
    _bannerTimer.cancel();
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
        final loc = widget.repo.userLocation;
        final shops = widget.repo.nearbyShopsSorted;
        final activeShop = shops.isNotEmpty ? shops.first : null;
        final inventory = activeShop != null
            ? widget.repo.inventoryForShop(activeShop.id)
            : <ShopInventoryItem>[];

        // Filter products if search is active
        final filteredProducts = inventory.where((item) {
          if (_searchQuery.trim().isEmpty) return true;
          final q = _searchQuery.trim().toLowerCase();
          return item.product.name.toLowerCase().contains(q) ||
              item.product.brand.toLowerCase().contains(q) ||
              item.product.category.toLowerCase().contains(q) ||
              item.product.searchTags.any((t) => t.toLowerCase().contains(q));
        }).toList();

        return Scaffold(
          backgroundColor: const Color(0xFFF5F7F5),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
              children: [
                // SECTION A – Location Header
                Row(
                  children: [
                    const Icon(Icons.location_on_rounded,
                        color: PurchoonyColors.brandGreen, size: 22),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'DELIVERING TO',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: PurchoonyColors.inkMuted,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            loc.areaColony,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: PurchoonyColors.ink,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => MapLocationPickerScreen(
                              initialLatitude: loc.latitude,
                              initialLongitude: loc.longitude,
                              initialLabel: loc.areaColony,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.edit_location_outlined, size: 15),
                      label: const Text('Change',
                          style: TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w700)),
                      style: TextButton.styleFrom(
                          foregroundColor: PurchoonyColors.brandGreen),
                    ),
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
                        isLabelVisible: widget.repo.totalCartItemCount > 0,
                        label: Text('${widget.repo.totalCartItemCount}'),
                        child: const Icon(Icons.shopping_cart_outlined),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // SECTION B – Prominent Search Bar
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search 500+ grocery & household items...',
                      hintStyle: const TextStyle(
                          fontSize: 13.5, color: PurchoonyColors.inkMuted),
                      prefixIcon: const Icon(Icons.search_rounded,
                          color: PurchoonyColors.brandGreen),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_searchQuery.isNotEmpty)
                            IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            ),
                          IconButton(
                            icon: Icon(
                              _listening
                                  ? Icons.mic_rounded
                                  : Icons.mic_none_rounded,
                              color: _listening
                                  ? PurchoonyColors.danger
                                  : PurchoonyColors.brandGreen,
                            ),
                            onPressed: _toggleVoiceSearch,
                            tooltip: _listening
                                ? 'Stop voice search'
                                : 'Search by voice',
                          ),
                        ],
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // SECTION C – Promotional Banner Carousel
                SizedBox(
                  height: 150,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      children: [
                        PageView.builder(
                          itemCount: _promoBanners.length,
                          controller: PageController(initialPage: _bannerIndex),
                          onPageChanged: (idx) =>
                              setState(() => _bannerIndex = idx),
                          itemBuilder: (context, index) {
                            final banner = _promoBanners[index];
                            return Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0xFF168447),
                                    Color(0xFF136A39)
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                              ),
                              padding: const EdgeInsets.all(20),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF4A62A),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            banner['badge']!,
                                            style: const TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          banner['title']!,
                                          style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          banner['subtitle']!,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFFEAF5EE),
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.asset(
                                      banner['image']!,
                                      width: 90,
                                      height: 90,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        Positioned(
                          bottom: 10,
                          right: 16,
                          child: Row(
                            children: List.generate(
                              _promoBanners.length,
                              (i) => Container(
                                width: _bannerIndex == i ? 18 : 6,
                                height: 6,
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 2),
                                decoration: BoxDecoration(
                                  color: _bannerIndex == i
                                      ? Colors.white
                                      : Colors.white54,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // SECTION D – Nearby Shops
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Shops Near You',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: PurchoonyColors.ink),
                    ),
                    Text(
                      '${shops.length} stores',
                      style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: PurchoonyColors.brandGreen),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 105,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: shops.length,
                    itemBuilder: (context, index) {
                      final shop = shops[index];
                      return Container(
                        width: 140,
                        margin: const EdgeInsets.only(right: 12),
                        child: Card(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: const BorderSide(
                                color: PurchoonyColors.hairline),
                          ),
                          child: InkWell(
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ShopCatalogScreen(
                                      repo: widget.repo, shop: shop),
                                ),
                              );
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.asset(
                                          shop.storefrontPhoto,
                                          width: 36,
                                          height: 36,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              const Icon(Icons.storefront,
                                                  size: 28),
                                        ),
                                      ),
                                      const Spacer(),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: shop.isOpen
                                              ? PurchoonyColors.brandGreenSoft
                                              : const Color(0xFFF4F4F5),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          shop.isOpen ? 'Open' : 'Closed',
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            color: shop.isOpen
                                                ? PurchoonyColors.brandGreen
                                                : PurchoonyColors.inkMuted,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Spacer(),
                                  Text(
                                    shop.name,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    '${shop.walkDistanceLabel} · ~${shop.etaMinutes}m',
                                    style: const TextStyle(
                                        fontSize: 10.5,
                                        color: PurchoonyColors.inkMuted),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 20),

                // SECTION E – Grocery Categories
                const Text(
                  'Shop By Category',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: PurchoonyColors.ink),
                ),
                const SizedBox(height: 10),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.82,
                  children: const [
                    _CategoryTile(
                        name: 'Fruits & Veg', asset: 'assets/products/oil.jpg'),
                    _CategoryTile(
                        name: 'Dairy & Milk',
                        asset: 'assets/products/butter.jpg'),
                    _CategoryTile(
                        name: 'Atta & Rice', asset: 'assets/products/rice.jpg'),
                    _CategoryTile(
                        name: 'Snacks & More',
                        asset: 'assets/products/oil.jpg'),
                  ],
                ),
                const SizedBox(height: 20),

                // SECTION F – Popular Products Grid (Two-column DMart grid)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _searchQuery.isNotEmpty
                          ? 'Search Results (${filteredProducts.length})'
                          : 'Popular Products',
                      style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: PurchoonyColors.ink),
                    ),
                    if (activeShop != null)
                      Text(
                        activeShop.name,
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: PurchoonyColors.brandGreen),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (activeShop == null || inventory.isEmpty)
                  const EmptyStateView(
                    icon: Icons.inventory_2_outlined,
                    title: 'No products available',
                    subtitle: 'Please select a nearby store to browse items.',
                  )
                else if (filteredProducts.isEmpty)
                  const EmptyStateView(
                    icon: Icons.search_off_rounded,
                    title: 'No matching items',
                    subtitle:
                        'Try searching for another grocery item or brand.',
                  )
                else
                  GridView.builder(
                    itemCount: filteredProducts.length,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.70,
                    ),
                    itemBuilder: (context, index) {
                      final item = filteredProducts[index];
                      final qty = widget.repo
                              .cartForShop(activeShop.id)[item.product.id] ??
                          0;
                      return _ProductGridCard(
                        item: item,
                        quantity: qty,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ProductDetailsScreen(
                                repo: widget.repo,
                                shop: activeShop,
                                item: item,
                              ),
                            ),
                          );
                        },
                        onAddQty: (newQty) {
                          widget.repo.setCartQuantity(
                              activeShop.id, item.product.id, newQty);
                        },
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.name, required this.asset});
  final String name;
  final String asset;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PurchoonyColors.hairline),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: CategoryVisualBadge(categoryName: name, size: 48),
        ),
        const SizedBox(height: 6),
        Text(
          name,
          style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: PurchoonyColors.ink),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _ProductGridCard extends StatelessWidget {
  const _ProductGridCard({
    required this.item,
    required this.quantity,
    required this.onTap,
    required this.onAddQty,
  });

  final ShopInventoryItem item;
  final int quantity;
  final VoidCallback onTap;
  final ValueChanged<int> onAddQty;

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
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: PurchoonyColors.hairline),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Product Thumbnail
              Center(
                child: SizedBox(
                  height: 90,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      ProductThumbnail(
                        name: item.product.name,
                        imageUrl: item.product.primaryImageUrl,
                        size: 84,
                        borderRadius: 10,
                        dimmed: !stocked,
                      ),
                      if (discountPercent > 0)
                        Positioned(
                          top: 0,
                          left: 0,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF4A62A),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '$discountPercent% off',
                              style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // Brand & Name
              Text(
                item.product.brand.toUpperCase(),
                style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: PurchoonyColors.inkMuted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                item.product.name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color:
                      stocked ? PurchoonyColors.ink : PurchoonyColors.inkMuted,
                  height: 1.2,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (item.product.packSize.trim().isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  item.product.packSize,
                  style: const TextStyle(
                      fontSize: 11, color: PurchoonyColors.inkMuted),
                ),
              ],
              const Spacer(),

              // Price & Action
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
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: stocked
                              ? PurchoonyColors.brandGreen
                              : PurchoonyColors.inkMuted,
                        ),
                      ),
                      if (hasDiscount)
                        Text(
                          formatRupees(item.product.mrp),
                          style: const TextStyle(
                            fontSize: 10.5,
                            decoration: TextDecoration.lineThrough,
                            color: PurchoonyColors.inkMuted,
                          ),
                        ),
                    ],
                  ),
                  if (!stocked)
                    const Text('Out of stock',
                        style: TextStyle(
                            fontSize: 10, color: PurchoonyColors.inkMuted))
                  else if (quantity == 0)
                    SizedBox(
                      height: 30,
                      child: OutlinedButton(
                        onPressed: () => onAddQty(1),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(54, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          side: const BorderSide(
                              color: PurchoonyColors.brandGreen, width: 1.2),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                        child: const Text('Add',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    )
                  else
                    Container(
                      height: 30,
                      decoration: BoxDecoration(
                        color: PurchoonyColors.brandGreen,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: () => onAddQty(quantity - 1),
                            icon: const Icon(Icons.remove,
                                color: Colors.white, size: 14),
                            constraints: const BoxConstraints(
                                minWidth: 26, minHeight: 30),
                            padding: EdgeInsets.zero,
                          ),
                          Text(
                            '$quantity',
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 12),
                          ),
                          IconButton(
                            onPressed: () => onAddQty(quantity + 1),
                            icon: const Icon(Icons.add,
                                color: Colors.white, size: 14),
                            constraints: const BoxConstraints(
                                minWidth: 26, minHeight: 30),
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
      ),
    );
  }
}
