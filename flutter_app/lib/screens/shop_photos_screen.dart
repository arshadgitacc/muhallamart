import 'package:flutter/material.dart';
import '../models/models.dart';
import '../theme/purchoony_theme.dart';

/// Full-screen zoomable multi-photo gallery for customer shop details
class ShopPhotosScreen extends StatefulWidget {
  const ShopPhotosScreen({
    super.key,
    required this.shop,
  });

  final KiranaShop shop;

  @override
  State<ShopPhotosScreen> createState() => _ShopPhotosScreenState();
}

class _ShopPhotosScreenState extends State<ShopPhotosScreen> {
  late final PageController _pageController;
  int _currentIndex = 0;

  List<String> get _photos {
    final list = <String>[];
    if (widget.shop.storefrontPhoto.trim().isNotEmpty) {
      list.add(widget.shop.storefrontPhoto.trim());
    }
    // Add graceful alternate photos if available or fallback
    if (list.isEmpty) {
      list.add('assets/products/oil.jpg');
    }
    return list;
  }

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

  @override
  Widget build(BuildContext context) {
    final photos = _photos;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          widget.shop.name,
          style: const TextStyle(
              color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      body: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: photos.length,
            onPageChanged: (idx) => setState(() => _currentIndex = idx),
            itemBuilder: (context, idx) {
              final photo = photos[idx];
              return Center(
                child: InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 4.0,
                  clipBehavior: Clip.none,
                  child: photo.startsWith('assets/')
                      ? Image.asset(
                          photo,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(
                              Icons.storefront,
                              color: Colors.white70,
                              size: 64),
                        )
                      : Image.network(
                          photo,
                          fit: BoxFit.contain,
                          loadingBuilder: (_, child, progress) {
                            if (progress == null) return child;
                            return const Center(
                              child: CircularProgressIndicator(
                                  color: PurchoonyColors.brandGreen),
                            );
                          },
                          errorBuilder: (_, __, ___) => const Icon(
                              Icons.storefront,
                              color: Colors.white70,
                              size: 64),
                        ),
                ),
              );
            },
          ),
          if (photos.length > 1)
            Positioned(
              bottom: 24,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_currentIndex + 1} / ${photos.length}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
