import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:purchoony/models/models.dart';
import 'package:purchoony/services/catalog_data_source.dart';
import 'package:purchoony/services/operational_data_source.dart';
import 'package:purchoony/services/purchoony_repository.dart';

class _FakeImageCatalogDataSource
    implements CatalogDataSource, ProductImageCatalogDataSource {
  _FakeImageCatalogDataSource({
    required this.products,
    this.imagesByProduct = const {},
  });

  final List<MasterProduct> products;
  final Map<String, List<MasterProductImage>> imagesByProduct;
  int fetchPrimaryCalls = 0;

  @override
  Future<CatalogPageResult> fetchActiveProducts({
    int limit = 20,
    int offset = 0,
    String? query,
  }) async {
    return CatalogPageResult(
      items: products,
      totalCount: products.length,
      hasMore: false,
      fromLiveSource: true,
    );
  }

  @override
  Future<MasterProduct?> findByBarcode(String barcode) async {
    for (final p in products) {
      if (p.barcode == barcode) return p;
    }
    return null;
  }

  @override
  Future<MasterProduct?> fetchProductById(String productId) async {
    for (final p in products) {
      if (p.id == productId) {
        final imgs = imagesByProduct[productId];
        return imgs == null ? p : p.copyWith(images: imgs);
      }
    }
    return null;
  }

  @override
  Future<List<MasterProductImage>> fetchProductImages(
    String masterProductId,
  ) async {
    return MasterProductImage.normalizeList(
      imagesByProduct[masterProductId] ?? const [],
    );
  }

  @override
  Future<MasterProductImage?> fetchPrimaryProductImage(
    String masterProductId,
  ) async {
    fetchPrimaryCalls++;
    final imgs = await fetchProductImages(masterProductId);
    if (imgs.isEmpty) return null;
    for (final img in imgs) {
      if (img.isPrimary) return img;
    }
    return imgs.first;
  }
}

void main() {
  const prodId = '11111111-1111-4111-8111-111111111111';

  group('Phase 7.1 — MasterProductImage & MasterProduct multi-image support', () {
    test('sorts deterministically and enforces at most one primary image', () {
      final t1 = DateTime.utc(2027, 1, 1, 10, 0);
      final t2 = DateTime.utc(2027, 1, 1, 10, 5);
      final normalized = MasterProductImage.normalizeList([
        MasterProductImage(
          id: 'img-c',
          masterProductId: prodId,
          imageUrl: 'https://cdn.example.com/c.jpg',
          displayOrder: 2,
          isPrimary: true,
          createdAt: t2,
        ),
        MasterProductImage(
          id: 'img-a',
          masterProductId: prodId,
          imageUrl: 'https://cdn.example.com/a.jpg',
          displayOrder: 0,
          isPrimary: true,
          createdAt: t1,
        ),
        MasterProductImage(
          id: 'img-b',
          masterProductId: prodId,
          imageUrl: 'https://cdn.example.com/b.jpg',
          displayOrder: 1,
          isPrimary: false,
          createdAt: t1,
        ),
        const MasterProductImage(
          id: 'img-invalid',
          masterProductId: prodId,
          imageUrl: 'javascript:alert(1)',
          displayOrder: 0,
        ),
        const MasterProductImage(
          id: 'img-placeholder',
          masterProductId: prodId,
          imageUrl: 'https://YOUR_PROJECT_REF.supabase.co/storage/test.jpg',
          displayOrder: 0,
        ),
      ]);

      expect(normalized.map((i) => i.id).toList(), ['img-a', 'img-b', 'img-c']);
      expect(normalized.where((i) => i.isPrimary).length, 1);
      expect(normalized.first.isPrimary, isTrue);
    });

    test('supports relative storage references while keeping networkUrl HTTP(S)-only', () {
      final img = MasterProductImage.fromSupabaseJson({
        'id': 'img-storage-1',
        'master_product_id': prodId,
        'image_url': 'product-images/atta-front.webp',
        'display_order': 0,
        'is_primary': true,
        'alt_text': 'Front pack photo',
      });

      expect(img, isNotNull);
      expect(img!.imageUrl, 'product-images/atta-front.webp');
      expect(img.networkUrl, isNull);
    });

    test('fromSupabaseJson parses embedded master_product_images and falls back to legacy image_url', () {
      final withGallery = MasterProduct.fromSupabaseJson({
        'id': prodId,
        'name': 'Shudh Chakki Atta',
        'brand': 'Aashirvaad',
        'category': 'Atta & Rice',
        'weight_label': '5 kg',
        'default_mrp': 295.0,
        'default_price': 275.0,
        'image_url': 'https://cdn.example.com/legacy.jpg',
        'is_active': true,
        'master_product_images': [
          {
            'id': 'img-2',
            'master_product_id': prodId,
            'image_url': 'https://cdn.example.com/back.jpg',
            'display_order': 2,
            'is_primary': false,
            'alt_text': 'Nutrition label',
          },
          {
            'id': 'img-1',
            'master_product_id': prodId,
            'image_url': 'https://cdn.example.com/front.jpg',
            'display_order': 0,
            'is_primary': true,
            'alt_text': 'Front pack',
          },
        ],
      });

      expect(withGallery.orderedImages.length, 2);
      expect(withGallery.primaryImage?.id, 'img-1');
      expect(withGallery.primaryImageUrl, 'https://cdn.example.com/front.jpg');
      expect(withGallery.imageUrl, 'https://cdn.example.com/legacy.jpg');
      expect(withGallery.imageUrls, [
        'https://cdn.example.com/front.jpg',
        'https://cdn.example.com/back.jpg',
      ]);
      expect(withGallery.hasImages, isTrue);

      final legacyOnly = MasterProduct.fromSupabaseJson({
        'id': '22222222-2222-4222-8222-222222222222',
        'name': 'Legacy Salt',
        'weight_label': '1 kg',
        'default_mrp': 28.0,
        'image_url': 'https://cdn.example.com/salt.jpg',
        'is_active': true,
      });
      expect(legacyOnly.orderedImages, isEmpty);
      expect(legacyOnly.primaryImage, isNull);
      expect(legacyOnly.primaryImageUrl, 'https://cdn.example.com/salt.jpg');
      expect(legacyOnly.imageUrls, ['https://cdn.example.com/salt.jpg']);
      expect(legacyOnly.hasImages, isTrue);

      final noImages = MasterProduct.fromSupabaseJson({
        'id': '33333333-3333-4333-8333-333333333333',
        'name': 'Loose Sugar',
        'weight_label': '1 kg',
        'default_mrp': 44.0,
        'is_active': true,
      });
      expect(noImages.orderedImages, isEmpty);
      expect(noImages.primaryImage, isNull);
      expect(noImages.primaryImageUrl, isNull);
      expect(noImages.imageUrls, isEmpty);
      expect(noImages.hasImages, isFalse);
    });

    test('toJson / fromJson roundtrip preserves images and handles legacy JSON without images', () {
      final product = MasterProduct(
        id: prodId,
        name: 'Toor Dal',
        brand: 'Tata',
        category: 'Dal & Pulses',
        packSize: '1 kg',
        mrp: 162,
        imageUrl: 'https://cdn.example.com/legacy-dal.jpg',
        images: [
          MasterProductImage(
            id: 'img-1',
            masterProductId: prodId,
            imageUrl: 'https://cdn.example.com/dal-1.jpg',
            displayOrder: 0,
            isPrimary: true,
            altText: 'Front',
            createdAt: DateTime.utc(2027, 1, 1),
          ),
          MasterProductImage(
            id: 'img-2',
            masterProductId: prodId,
            imageUrl: 'https://cdn.example.com/dal-2.jpg',
            displayOrder: 1,
            isPrimary: false,
          ),
        ],
      );

      final roundtrip = MasterProduct.fromJson(product.toJson());
      expect(roundtrip.orderedImages.length, 2);
      expect(roundtrip.primaryImageUrl, 'https://cdn.example.com/dal-1.jpg');
      expect(roundtrip.imageUrl, 'https://cdn.example.com/legacy-dal.jpg');

      final legacyJson = Map<String, dynamic>.from(product.toJson())
        ..remove('images');
      final legacyParsed = MasterProduct.fromJson(legacyJson);
      expect(legacyParsed.orderedImages, isEmpty);
      expect(legacyParsed.primaryImageUrl, 'https://cdn.example.com/legacy-dal.jpg');
    });
  });

  group('Phase 7.1 — SupabaseReadOnlyCatalogDataSource read access', () {
    test('falls back cleanly when master_product_images relation is not yet deployed', () async {
      final seenSelects = <String>[];
      final client = MockClient((req) async {
        seenSelects.add(req.url.queryParameters['select'] ?? '');
        if ((req.url.queryParameters['select'] ?? '')
            .contains('master_product_images')) {
          return http.Response(
            jsonEncode({
              'code': 'PGRST200',
              'message':
                  "Could not find a relationship between 'master_products' and 'master_product_images' in the schema cache",
            }),
            400,
          );
        }
        return http.Response(
          jsonEncode([
            {
              'id': prodId,
              'name': 'Atta',
              'weight_label': '5 kg',
              'default_mrp': 245,
              'image_url': 'https://cdn.example.com/atta.jpg',
              'is_active': true,
            },
          ]),
          200,
        );
      });

      final ds = SupabaseReadOnlyCatalogDataSource(
        baseUrl: 'https://example.supabase.co',
        publishableKey: 'sb_publishable_test',
        httpClient: client,
      );
      final page = await ds.fetchActiveProducts(limit: 10, offset: 0);

      expect(page.fromLiveSource, isTrue);
      expect(page.items.length, 1);
      expect(page.items.first.primaryImageUrl, 'https://cdn.example.com/atta.jpg');
      expect(seenSelects.length, 2);
      expect(seenSelects.first, contains('master_product_images('));
      expect(seenSelects.last, isNot(contains('master_product_images(')));
    });

    test('fetches ordered images and primary image (limit=1) directly', () async {
      final seenRequests = <Uri>[];
      final client = MockClient((req) async {
        seenRequests.add(req.url);
        if (req.url.queryParameters['limit'] == '1') {
          return http.Response(
            jsonEncode([
              {
                'id': 'img-primary',
                'master_product_id': prodId,
                'image_url': 'https://cdn.example.com/primary.jpg',
                'display_order': 0,
                'is_primary': true,
              },
            ]),
            200,
          );
        }
        return http.Response(
          jsonEncode([
            {
              'id': 'img-2',
              'master_product_id': prodId,
              'image_url': 'https://cdn.example.com/second.jpg',
              'display_order': 1,
              'is_primary': false,
            },
            {
              'id': 'img-primary',
              'master_product_id': prodId,
              'image_url': 'https://cdn.example.com/primary.jpg',
              'display_order': 0,
              'is_primary': true,
            },
          ]),
          200,
        );
      });

      final ds = SupabaseReadOnlyCatalogDataSource(
        baseUrl: 'https://example.supabase.co',
        publishableKey: 'sb_publishable_test',
        httpClient: client,
      );

      final all = await ds.fetchProductImages(prodId);
      final primary = await ds.fetchPrimaryProductImage(prodId);

      expect(all.map((e) => e.id).toList(), ['img-primary', 'img-2']);
      expect(primary?.id, 'img-primary');
      expect(seenRequests.first.path, '/rest/v1/master_product_images');
      expect(
        seenRequests.first.queryParameters['order'],
        'display_order.asc,is_primary.desc,created_at.asc,id.asc',
      );
      expect(seenRequests.last.queryParameters['limit'], '1');
      expect(
        seenRequests.last.queryParameters['order'],
        'is_primary.desc,display_order.asc,created_at.asc,id.asc',
      );
    });
  });

  group('Phase 7.1 — Repository, demo mode, and CSV persistence compatibility', () {
    test('PurchoonyRepository fetches images and preserves shop prices & stock', () async {
      const baseProduct = MasterProduct(
        id: prodId,
        name: 'Fortune Oil',
        brand: 'Fortune',
        category: 'Oil & Ghee',
        packSize: '1 L',
        mrp: 148,
        defaultPrice: 145,
        barcode: '8906007281014',
        imageUrl: 'https://cdn.example.com/oil-legacy.jpg',
        isLiveCatalogItem: true,
      );
      final gallery = [
        const MasterProductImage(
          id: 'img-oil-2',
          masterProductId: prodId,
          imageUrl: 'https://cdn.example.com/oil-back.jpg',
          displayOrder: 1,
          isPrimary: false,
        ),
        const MasterProductImage(
          id: 'img-oil-1',
          masterProductId: prodId,
          imageUrl: 'https://cdn.example.com/oil-front.jpg',
          displayOrder: 0,
          isPrimary: true,
        ),
      ];
      final fakeDs = _FakeImageCatalogDataSource(
        products: [baseProduct],
        imagesByProduct: {prodId: gallery},
      );
      final repo = PurchoonyRepository(
        catalogDataSource: fakeDs,
        operationalDataSource:
            LocalOperationalDataSource(store: InMemoryKeyValueStore()),
        autoLoadLiveCatalog: false,
      );
      await repo.initialize();
      await repo.loadLiveCatalog(reset: true);
      repo.updateStockItem(shopId: 'shop-1', productId: prodId, price: 139);

      final fetchedImgs = await repo.fetchProductImages(prodId);
      expect(fetchedImgs.map((i) => i.id).toList(), ['img-oil-1', 'img-oil-2']);
      expect(repo.primaryImageForProduct(prodId)?.id, 'img-oil-1');
      expect(repo.imagesForProduct(prodId).length, 2);

      final shopItem = repo.inventoryForShop('shop-1').firstWhere(
            (i) => i.product.id == prodId,
          );
      expect(shopItem.price, 139);
      expect(shopItem.product.barcode, '8906007281014');
      expect(
        shopItem.product.primaryImageUrl,
        'https://cdn.example.com/oil-front.jpg',
      );

      final primaryFetched = await repo.fetchPrimaryProductImage(prodId);
      expect(primaryFetched?.id, 'img-oil-1');
      expect(fakeDs.fetchPrimaryCalls, 1);

      // CSV roundtrip preserves gallery images.
      final csv = repo.exportOperationalCsvBundle();
      expect(csv['master_products.csv'], contains('images_json'));
      final imported = LocalOperationalDataSource(store: InMemoryKeyValueStore())
          .importCsvBundle(csv, baseDefaults: repo.buildOperationalSnapshot());
      expect(imported.success, isTrue);
      expect(
        imported.snapshot?.cachedProducts[prodId]?.orderedImages.length,
        2,
      );
      repo.dispose();
    });

    test('LocalDemoCatalogDataSource works offline with zero Supabase dependency', () async {
      const demoDs = LocalDemoCatalogDataSource();
      final p = await demoDs.fetchProductById('p1');
      expect(p, isNotNull);
      expect(await demoDs.fetchProductImages('p1'), isEmpty);
      expect(await demoDs.fetchPrimaryProductImage('p1'), isNull);
    });
  });
}
