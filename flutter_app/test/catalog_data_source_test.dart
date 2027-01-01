import 'package:flutter_test/flutter_test.dart';

import 'package:purchoony/models/models.dart';
import 'package:purchoony/services/catalog_data_source.dart';
import 'package:purchoony/services/purchoony_repository.dart';

class _FakeLiveCatalogDataSource implements CatalogDataSource {
  _FakeLiveCatalogDataSource({required this.failWith});

  final String? failWith;

  @override
  Future<CatalogPageResult> fetchActiveProducts({
    int limit = 20,
    int offset = 0,
    String? query,
  }) async {
    if (failWith != null) {
      return CatalogPageResult(
        items: const [],
        hasMore: false,
        fromLiveSource: false,
        errorMessage: failWith,
      );
    }
    return const CatalogPageResult(
      items: [
        MasterProduct(
          id: '2178203f-98c7-4b13-8256-44a26eb56007',
          slug: 'maggi-2min-masala',
          name: '2-Minute Masala Noodles',
          brand: 'Maggi',
          category: 'Noodles & Staples',
          packSize: '70g',
          mrp: 14,
          defaultPrice: 14,
          isActive: true,
          isLiveCatalogItem: true,
        ),
      ],
      totalCount: 1,
      hasMore: false,
      fromLiveSource: true,
    );
  }

  @override
  Future<MasterProduct?> findByBarcode(String barcode) async => null;
}

void main() {
  test('MasterProduct.fromSupabaseJson maps live schema and sanitizes placeholder URLs', () {
    final product = MasterProduct.fromSupabaseJson({
      'id': '39745b37-e025-4188-a0cd-19335306153c',
      'slug': 'aashirvaad-chakki-atta',
      'sku': 'B98-STP-001',
      'barcode_ean': '8901725121112',
      'category_id': '0746c1b2-d60f-4f00-b15b-149d5d5d0370',
      'brand_id': 'b1',
      'name': 'Shudh Chakki Atta',
      'weight_label': '5kg',
      'net_weight_value': 5,
      'net_weight_unit': 'kg',
      'default_mrp': 250.0,
      'default_price': 225.0,
      'is_veg': true,
      'description': 'Whole wheat atta',
      'image_url': 'https://YOUR_PROJECT_REF.supabase.co/storage/v1/object/public/product-images/test.jpg',
      'search_tags': ['atta', 'flour'],
      'is_active': true,
      'categories': {'id': 'c1', 'name': 'Noodles & Staples'},
      'brands': {'id': 'b1', 'name': 'Aashirvaad'},
    });

    expect(product.id, '39745b37-e025-4188-a0cd-19335306153c');
    expect(product.name, 'Shudh Chakki Atta');
    expect(product.category, 'Noodles & Staples');
    expect(product.brand, 'Aashirvaad');
    expect(product.weightLabel, '5kg');
    expect(product.defaultMrp, 250.0);
    expect(product.referencePrice, 225.0);
    expect(product.barcodeEan, '8901725121112');
    expect(product.imageUrl, isNull);
    expect(product.isLiveCatalogItem, isTrue);
  });

  test('PurchoonyRepository merges live catalog items while preserving demo orders', () async {
    final repo = PurchoonyRepository(
      catalogDataSource: _FakeLiveCatalogDataSource(failWith: null),
    );
    await Future<void>.delayed(Duration.zero);

    expect(repo.catalogMode, CatalogSourceMode.liveSupabase);
    expect(repo.loadedLiveProductCount, 1);
    expect(
      repo.inventoryForShop('shop-1').any(
        (i) => i.product.id == '2178203f-98c7-4b13-8256-44a26eb56007',
      ),
      isTrue,
    );
    expect(repo.orders, isNotEmpty);
    repo.dispose();
  });

  test('PurchoonyRepository falls back cleanly when live catalog is denied or offline', () async {
    final repo = PurchoonyRepository(
      catalogDataSource: _FakeLiveCatalogDataSource(failWith: 'HTTP 401: denied'),
    );
    await Future<void>.delayed(Duration.zero);

    expect(repo.catalogMode, CatalogSourceMode.localFallback);
    expect(repo.catalogDiagnosticMessage, 'HTTP 401: denied');
    expect(repo.masterProducts.length, greaterThanOrEqualTo(12));
    repo.dispose();
  });
}
