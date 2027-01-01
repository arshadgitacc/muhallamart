import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/location_service.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'map_location_picker_screen.dart';
import 'multi_cart_screen.dart';
import 'notifications_sheet.dart';
import 'shop_catalog_screen.dart';

/// Screen 02 — Nearby Kirana Shops (foreground location + manual fallback)
class NearbyShopsScreen extends StatefulWidget {
  const NearbyShopsScreen({super.key, required this.repo});

  final PurchoonyRepository repo;

  @override
  State<NearbyShopsScreen> createState() => _NearbyShopsScreenState();
}

class _NearbyShopsScreenState extends State<NearbyShopsScreen> {
  String _query = '';
  bool _locating = false;

  Future<void> _openLocationSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Set your location',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: PurchoonyColors.ink,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Purchoony checks your location only while the app is open to sort registered kirana shops near you. You can also choose an area manually.',
                style: TextStyle(
                  fontSize: 13.5,
                  color: PurchoonyColors.inkMuted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _locating
                      ? null
                      : () async {
                          Navigator.of(sheetCtx).pop();
                          await _requestForegroundLocation();
                        },
                  icon: const Icon(Icons.my_location_rounded, size: 18),
                  label: const Text('Use GPS & pick on map'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 44,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    Navigator.of(sheetCtx).pop();
                    await _openMapPicker(
                      seedLat: widget.repo.userLocation.latitude,
                      seedLng: widget.repo.userLocation.longitude,
                    );
                  },
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Pick location on OpenStreetMap'),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Or pick a neighborhood manually',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: PurchoonyColors.inkMuted,
                ),
              ),
              const SizedBox(height: 8),
              ...LocationService.presets.map((preset) {
                final active = widget.repo.userLocation.areaColony == preset.label &&
                    widget.repo.userLocation.source == LocationSource.manual;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: Icon(
                    active ? Icons.location_on_rounded : Icons.location_on_outlined,
                    color: active ? PurchoonyColors.brandGreen : PurchoonyColors.inkMuted,
                  ),
                  title: Text(
                    preset.label,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${preset.latitude.toStringAsFixed(4)}, ${preset.longitude.toStringAsFixed(4)}',
                    style: const TextStyle(fontSize: 12, color: PurchoonyColors.inkMuted),
                  ),
                  onTap: () {
                    widget.repo.setUserLocation(
                      UserLocation(
                        areaColony: preset.label,
                        latitude: preset.latitude,
                        longitude: preset.longitude,
                        source: LocationSource.manual,
                      ),
                    );
                    Navigator.of(sheetCtx).pop();
                  },
                );
              }),
            ],
          ),
        );
      },
    );
  }

  Future<void> _requestForegroundLocation() async {
    final allow = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Allow location access?'),
        content: const Text(
          'Purchoony uses foreground location only while you browse so it can calculate distance to registered kirana shops near you. We do not track your location in the background.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Set manually'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Allow while using app'),
          ),
        ],
      ),
    );

    if (allow != true || !mounted) return;

    setState(() => _locating = true);
    try {
      final result = await LocationService.fetchCurrentForegroundLocation();
      if (!mounted) return;
      if (!result.permissionGranted || result.location == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.message ??
                  'Could not get GPS right now. Drag the pin on the map instead.',
            ),
          ),
        );
        await _openMapPicker(
          seedLat: widget.repo.userLocation.latitude,
          seedLng: widget.repo.userLocation.longitude,
          hasLocationPermission: false,
        );
        return;
      }
      final loc = result.location!;
      await _openMapPicker(
        seedLat: loc.latitude,
        seedLng: loc.longitude,
        hasLocationPermission: true,
      );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _openMapPicker({
    required double seedLat,
    required double seedLng,
    bool hasLocationPermission = false,
  }) async {
    final picked = await Navigator.of(context).push<PickedMapLocation>(
      MaterialPageRoute(
        builder: (_) => MapLocationPickerScreen(
          initialLatitude: seedLat,
          initialLongitude: seedLng,
          initialLabel: widget.repo.userLocation.areaColony,
          nearbyShops: widget.repo.nearbyShopsSorted,
          hasLocationPermission: hasLocationPermission,
        ),
      ),
    );
    if (picked == null || !mounted) return;
    widget.repo.setUserLocation(
      UserLocation(
        areaColony: picked.label,
        latitude: picked.latitude,
        longitude: picked.longitude,
        source: picked.source,
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Showing shops near ${picked.label}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final loc = widget.repo.userLocation;
        final q = _query.trim().toLowerCase();
        final filtered = widget.repo.nearbyShopsSorted.where((shop) {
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
              if (widget.repo.totalCartItemCount > 0)
                IconButton(
                  tooltip: 'My shop carts',
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => MultiCartScreen(repo: widget.repo),
                      ),
                    );
                  },
                  icon: Badge(
                    label: Text('${widget.repo.totalCartItemCount}'),
                    child: const Icon(Icons.shopping_cart_outlined, size: 22),
                  ),
                ),
              IconButton(
                tooltip: 'Order alerts',
                onPressed: () => showNotificationsSheet(context, widget.repo),
                icon: Badge(
                  isLabelVisible: widget.repo.unreadNotificationCount > 0,
                  label: Text('${widget.repo.unreadNotificationCount}'),
                  child: const Icon(Icons.notifications_outlined, size: 22),
                ),
              ),
              TextButton.icon(
                onPressed: _openLocationSheet,
                icon: Icon(
                  loc.source == LocationSource.gps
                      ? Icons.my_location_rounded
                      : Icons.location_on_outlined,
                  size: 16,
                  color: PurchoonyColors.brandGreen,
                ),
                label: Text(
                  loc.areaColony.split(',').first,
                  style: const TextStyle(
                    fontSize: 13,
                    color: PurchoonyColors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 4),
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
              InkWell(
                onTap: _openLocationSheet,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${loc.areaColony} · ${loc.source == LocationSource.gps ? 'Current location' : 'Manual location'}',
                          style: const TextStyle(fontSize: 13.5, color: PurchoonyColors.inkMuted),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        _locating ? 'Locating...' : 'Change',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: PurchoonyColors.brandGreen,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'Search shops or daily items',
                  prefixIcon: Icon(Icons.search_rounded, color: PurchoonyColors.inkMuted),
                ),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [0.5, 1.0, 3.0, 0.0].map((radius) {
                    final selected = widget.repo.maxRadiusKm == radius;
                    final label = radius == 0.0
                        ? 'All distances'
                        : radius < 1
                            ? 'Within ${(radius * 1000).round()} m'
                            : 'Within ${radius.toInt()} km';
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(label),
                        selected: selected,
                        selectedColor: PurchoonyColors.brandGreenSoft,
                        onSelected: (_) => widget.repo.setSearchRadiusKm(radius),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 14),
              if (widget.repo.savedBaskets.isNotEmpty && filtered.isNotEmpty) ...[
                const Text(
                  'Saved Monthly Baskets',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: PurchoonyColors.ink),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: widget.repo.savedBaskets.map((basket) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: ActionChip(
                          avatar: const Icon(Icons.shopping_basket_outlined, size: 16, color: PurchoonyColors.brandGreen),
                          label: Text('${basket.name} · ${formatRupees(basket.total)}'),
                          onPressed: () {
                            final shop = filtered.first;
                            widget.repo.loadBasketToCart(basket, shop);
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ShopCatalogScreen(repo: widget.repo, shop: shop),
                              ),
                            );
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              if (filtered.isEmpty)
                const EmptyStateView(
                  icon: Icons.storefront_outlined,
                  title: 'No shops in this distance range',
                  subtitle: 'Try widening the radius or changing your area manually.',
                )
              else
                ...filtered.map((shop) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ShopCard(
                        shop: shop,
                        distanceLabel: shop.distanceLabelFrom(loc.latitude, loc.longitude),
                        stockedCount: widget.repo.stockedCountForShop(shop.id),
                        cartCount: widget.repo.cartItemCountForShop(shop.id),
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
    required this.distanceLabel,
    required this.stockedCount,
    required this.cartCount,
    required this.onOpen,
  });

  final KiranaShop shop;
  final String distanceLabel;
  final int stockedCount;
  final int cartCount;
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () {
                      showDialog<void>(
                        context: context,
                        builder: (ctx) => Dialog(
                          backgroundColor: Colors.black,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Image.asset(shop.storefrontPhoto, fit: BoxFit.contain),
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Close', style: TextStyle(color: Colors.white)),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset(
                        shop.storefrontPhoto,
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 56,
                          height: 56,
                          color: const Color(0xFFF3F4F2),
                          child: const Icon(Icons.storefront_outlined, color: PurchoonyColors.inkSubtle),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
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
                        const SizedBox(height: 4),
                        Text(
                          '$distanceLabel · ~${shop.etaMinutes} min · ${shop.deliveryRadiusKm.toStringAsFixed(1)} km radius',
                          style: const TextStyle(fontSize: 13, color: PurchoonyColors.inkMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${shop.openStatusText} · Min ${formatRupees(shop.minOrderAmount)} · $stockedCount stocked',
                style: const TextStyle(fontSize: 13, color: PurchoonyColors.inkMuted),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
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
                  if (cartCount > 0) ...[
                    const SizedBox(width: 12),
                    Text(
                      '$cartCount in cart',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: PurchoonyColors.brandGreen,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
