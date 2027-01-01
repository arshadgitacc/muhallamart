import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:purchoony/models/models.dart';
import 'package:purchoony/services/catalog_data_source.dart';
import 'package:purchoony/services/operational_data_source.dart';
import 'package:purchoony/services/purchoony_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 5B — Operational Data & Snapshot Integrity', () {
    test('OperationalSnapshot.fromJson deduplicates records and filters invalid relationships', () {
      final raw = {
        'schema_version': 1,
        'seeded_demo_initialized': true,
        'next_order_seq': -5,
        'max_radius_km': -1,
        'active_shop_id': 'missing-shop',
        'users': [
          {
            'account': {
              'id': 'u-1',
              'email': 'Alice@Example.com',
              'full_name': 'Alice',
              'phone': '9999900001',
              'area_colony': 'Block A',
              'role': 'customer',
              'email_verified': true,
            },
            'password': 'pw',
          },
          // Duplicate email (case-insensitive)
          {
            'account': {
              'id': 'u-2',
              'email': 'alice@example.com',
              'full_name': 'Alice Dup',
              'phone': '9999900002',
              'area_colony': 'Block A',
              'role': 'customer',
              'email_verified': true,
            },
            'password': 'pw',
          },
        ],
        'shops': [
          {'id': 's-1', 'name': 'Shop One'},
          {'id': 's-1', 'name': 'Shop One Dup'},
        ],
        'cached_products': {
          'prod-1': {
            'id': 'prod-1',
            'name': 'Salt',
            'default_mrp': 28,
            'default_price': 28,
          },
        },
        'shop_inventories': [
          {'shop_id': 's-1', 'product_id': 'prod-1', 'price': 28, 'is_stocked': true},
          // Duplicate composite key
          {'shop_id': 's-1', 'product_id': 'prod-1', 'price': 99, 'is_stocked': false},
          // Invalid shop
          {'shop_id': 's-missing', 'product_id': 'prod-1', 'price': 28, 'is_stocked': true},
        ],
        'carts_by_shop': {
          's-1': {'prod-1': 2, 'prod-ghost': 5},
          's-missing': {'prod-1': 1},
        },
        'orders': [
          {
            'id': 'ord-1',
            'order_code': 'PC-1100',
            'shop_id': 's-1',
            'status': 'placed',
            'placed_at': '2027-01-01T10:00:00.000Z',
            'items': [],
            'logs': [],
          },
          // Duplicate order code
          {
            'id': 'ord-2',
            'order_code': 'PC-1100',
            'shop_id': 's-1',
            'status': 'placed',
            'placed_at': '2027-01-01T10:01:00.000Z',
            'items': [],
            'logs': [],
          },
        ],
        'issues': [
          {'id': 'iss-1', 'order_id': 'ord-1', 'item_name': 'Salt', 'reason': 'missing'},
          // Dangling order_id
          {'id': 'iss-2', 'order_id': 'ord-missing', 'item_name': 'Salt', 'reason': 'missing'},
        ],
        'addresses': [
          {'id': 'a-1', 'label': 'Home', 'house_flat': '101'},
          {'id': 'a-1', 'label': 'Home Dup', 'house_flat': '102'},
        ],
        'notifications': [
          {'id': 'n-1', 'title': 'Hi', 'body': 'Test'},
          {'id': 'n-1', 'title': 'Hi Dup', 'body': 'Test'},
        ],
        'acknowledged_shop_order_ids': ['ord-1', 'ord-1'],
      };

      final snap = OperationalSnapshot.fromJson(raw);
      expect(snap.nextOrderSeq, 1043);
      expect(snap.maxRadiusKm, 3.0);
      expect(snap.users.length, 1);
      expect(snap.shops.length, 1);
      expect(snap.shopInventories['s-1']!.length, 1);
      expect(snap.shopInventories['s-1']!.first.price, 28);
      expect(snap.cartsByShop, {'s-1': {'prod-1': 2}});
      expect(snap.orders.length, 1);
      expect(snap.issues.length, 1);
      expect(snap.addresses.length, 1);
      expect(snap.notifications.length, 1);
      expect(snap.acknowledgedShopOrderIds, ['ord-1']);
    });

    test('isUuidFormat accurately distinguishes RFC-4122 UUIDs from legacy demo IDs', () {
      expect(isUuidFormat(generateUuidV4()), isTrue);
      expect(isUuidFormat('147251a6-ef18-479a-9f75-ac72eb3ae508'), isTrue);
      expect(isUuidFormat('p1'), isFalse);
      expect(isUuidFormat('shop-1'), isFalse);
      expect(isUuidFormat(''), isFalse);
      expect(isUuidFormat(null), isFalse);
    });
  });

  group('Phase 5B — Complete CSV Round-Trip & Overwrite Protection', () {
    test('CSV bundle preserves metadata, master_products extended fields, khata, and UUIDs', () async {
      final store1 = InMemoryKeyValueStore();
      final repo1 = PurchoonyRepository(
        catalogDataSource: const LocalDemoCatalogDataSource(),
        operationalDataSource: LocalOperationalDataSource(store: store1),
        autoLoadLiveCatalog: false,
      );
      await repo1.initialize();

      const liveUuid = '147251a6-ef18-479a-9f75-ac72eb3ae508';
      final liveProduct = MasterProduct.fromSupabaseJson({
        'id': liveUuid,
        'slug': 'parle-hide-and-seek',
        'sku': 'B98-BIS-004',
        'barcode_ean': '8901719110012',
        'category_id': '50866e94-afa9-4abc-8fbe-275bb411755f',
        'brand_id': 'f5484a3e-830f-4d1c-9aeb-41eda99f78a5',
        'name': 'Hide & Seek Choco',
        'weight_label': '120g',
        'net_weight_value': 120.0,
        'net_weight_unit': 'g',
        'default_mrp': 30.0,
        'default_price': 28.0,
        'is_veg': true,
        'tagline': 'Moulded Choco Chip',
        'description': 'Crisp dark chocolate-chip cookies.',
        'ingredients': 'Wheat Flour, Choco Chips',
        'search_tags': ['parle', 'cookies'],
        'is_active': true,
        'categories': {'id': '50866e94-afa9-4abc-8fbe-275bb411755f', 'name': 'Biscuits'},
        'brands': {'id': 'f5484a3e-830f-4d1c-9aeb-41eda99f78a5', 'name': 'Parle'},
      });

      repo1.masterProducts.add(liveProduct);
      repo1.inventoryForShop('shop-1').add(
            ShopInventoryItem(
              shopId: 'shop-1',
              product: liveProduct,
              price: 27,
              isStocked: true,
            ),
          );
      repo1.toggleIncomingAlertSound(false);
      await repo1.flushPersistence();

      final bundle = repo1.exportOperationalCsvBundle();
      expect(bundle.keys, containsAll([
        'metadata.csv',
        'master_products.csv',
        'khata_entries.csv',
        'profiles.csv',
        'shops.csv',
        'shop_inventory.csv',
        'orders.csv',
        'order_items.csv',
        'order_status_logs.csv',
      ]));

      // Clean import without baseDefaults verifies no silent loss.
      final standalone = OperationalCsvCodec.importBundle(bundle);
      expect(standalone.success, isTrue, reason: standalone.errors.join('; '));
      final importedProduct = standalone.snapshot!.cachedProducts[liveUuid];
      expect(importedProduct, isNotNull);
      expect(importedProduct!.sku, 'B98-BIS-004');
      expect(importedProduct.ingredients, 'Wheat Flour, Choco Chips');
      expect(importedProduct.searchTags, ['parle', 'cookies']);
      expect(standalone.snapshot!.khataEntries.length, repo1.khataEntries.length);
      expect(standalone.snapshot!.incomingAlertSoundEnabled, isFalse);

      // Accidental overwrite guard blocks blind replacement when data exists.
      final blocked = await repo1.importOperationalCsvBundle(
        bundle,
        allowOverwrite: false,
      );
      expect(blocked.success, isFalse);
      expect(blocked.errors.first, contains('allowOverwrite'));

      // Invalid duplicate profile email and invalid order status are rejected.
      final bad = Map<String, String>.from(bundle);
      bad['orders.csv'] =
          '${bad['orders.csv']}ord-bad,PC-9999,shop-1,Shop,999,Cust,999,Addr,,not_a_status,2027-01-01T00:00:00Z,,,,deliverNow,cod,,,Self,false\n';
      final rejected = OperationalCsvCodec.importBundle(bad);
      expect(rejected.success, isFalse);
      expect(rejected.errors.any((e) => e.contains('invalid status')), isTrue);

      repo1.dispose();
    });
  });

  group('Phase 5B — Order, Inventory & Approval Integrity', () {
    test('Duplicate order guard differentiates distinct items within 3 seconds', () async {
      final repo = PurchoonyRepository(
        catalogDataSource: const LocalDemoCatalogDataSource(),
        operationalDataSource: LocalOperationalDataSource(store: InMemoryKeyValueStore()),
        autoLoadLiveCatalog: false,
      );
      await repo.initialize();

      final shop1 = repo.shops.firstWhere((s) => s.id == 'shop-1');
      repo.setCartQuantity('shop-1', 'p1', 1);
      final orderA = repo.placeOrder(
        shop: shop1,
        deliveryAddress: 'Flat 101',
        deliveryNote: '',
      );

      // Exact same items & address within 3s -> deduplicated to orderA
      repo.setCartQuantity('shop-1', 'p1', 1);
      final orderADup = repo.placeOrder(
        shop: shop1,
        deliveryAddress: 'Flat 101',
        deliveryNote: '',
      );
      expect(orderADup.id, orderA.id);

      // Different product (same item count = 1) within 3s -> MUST create orderB
      repo.setCartQuantity('shop-1', 'p3', 1);
      final orderB = repo.placeOrder(
        shop: shop1,
        deliveryAddress: 'Flat 101',
        deliveryNote: '',
      );
      expect(orderB.id, isNot(orderA.id));
      expect(orderB.orderCode, isNot(orderA.orderCode));
      expect(orderB.paymentMethod, PaymentMethod.cod);

      repo.dispose();
    });

    test('Order state guards block premature close, cancel after delivery, and non-finite weights/prices', () async {
      final repo = PurchoonyRepository(
        catalogDataSource: const LocalDemoCatalogDataSource(),
        operationalDataSource: LocalOperationalDataSource(store: InMemoryKeyValueStore()),
        autoLoadLiveCatalog: false,
      );
      await repo.initialize();

      final shop1 = repo.shops.firstWhere((s) => s.id == 'shop-1');
      repo.setCartQuantity('shop-1', 'p1', 1);
      final order = repo.placeOrder(
        shop: shop1,
        deliveryAddress: 'Flat 101',
        deliveryNote: '',
      );

      // Cannot close before delivered
      repo.customerCloseOrder(order.id, rating: 5);
      expect(order.status, OrderStatus.placed);

      // Cannot approve missing update when not in missingItemAlert
      repo.customerApproveMissingUpdate(orderId: order.id, acceptSubstitutes: false);
      expect(order.status, OrderStatus.placed);

      // Valid forward progression
      repo.shopReviewSubmit(orderId: order.id, sendMissingAlert: false);
      expect(order.status, OrderStatus.packing);
      repo.markOutForDelivery(order.id);
      expect(order.status, OrderStatus.outForDelivery);
      repo.markDelivered(order.id);
      expect(order.status, OrderStatus.delivered);

      // Cannot cancel after delivered
      repo.cancelOrder(order.id);
      expect(order.status, OrderStatus.delivered);

      // Close succeeds from delivered, rating clamped to valid range
      repo.customerCloseOrder(order.id, rating: 5);
      expect(order.status, OrderStatus.closed);
      expect(order.deliveryRating, 5);

      // Non-finite inventory price updates are ignored
      final beforePrice = repo.inventoryForShop('shop-1').firstWhere((i) => i.product.id == 'p1').price;
      repo.updateStockItem(shopId: 'shop-1', productId: 'p1', price: double.nan);
      repo.updateStockItem(shopId: 'shop-1', productId: 'p1', price: double.infinity);
      final afterPrice = repo.inventoryForShop('shop-1').firstWhere((i) => i.product.id == 'p1').price;
      expect(afterPrice, beforePrice);

      // Cart rejects unknown shop/product
      repo.setCartQuantity('unknown-shop', 'p1', 1);
      repo.setCartQuantity('shop-1', 'unknown-product', 1);
      expect(repo.totalCartItemCount, 0);

      // OrderItem guards negative substitute price
      final badSubItem = OrderItem(
        id: 'oi-neg',
        productId: 'p1',
        productName: 'Atta',
        packSize: '5 kg',
        unitPrice: 245,
        quantity: 1,
        availability: ItemAvailability.missing,
        customerChoice: CustomerMissingChoice.acceptedSubstitute,
        substitutePrice: -50,
      );
      expect(badSubItem.lineTotal, 0);

      repo.dispose();
    });

    test('Repeated Admin approval is idempotent and approved shops cannot be rejected', () async {
      final repo = PurchoonyRepository(
        catalogDataSource: const LocalDemoCatalogDataSource(),
        operationalDataSource: LocalOperationalDataSource(store: InMemoryKeyValueStore()),
        autoLoadLiveCatalog: false,
      );
      await repo.initialize();

      await repo.signUpWithEmail(
        email: 'Owner@Example.com',
        password: 'Password@1',
        fullName: 'Owner Test',
        phone: '+919900001122',
        areaColony: 'Indiranagar',
        role: UserRole.shopkeeper,
      );
      await repo.verifyEmailOtp(
        email: 'Owner@Example.com',
        code: PurchoonyRepository.fixedDemoOtp,
        purpose: EmailOtpPurpose.signup,
      );
      final req = await repo.submitShopOnboardingRequest(
        shopName: 'Idempotent Kirana',
        ownerName: 'Owner Test',
        phone: '+919900001122',
        streetLandmark: '1st Cross',
        area: 'Indiranagar',
        openTime: '7:00 AM',
        closeTime: '10:00 PM',
        minOrderAmount: 100,
        categories: const ['Dairy'],
      );

      final shopCountBefore = repo.shops.length;
      await repo.adminApproveShopRequest(req.id);
      await repo.adminApproveShopRequest(req.id); // Must not duplicate
      expect(repo.shops.length, shopCountBefore + 1);

      // Approved shop cannot be rejected
      await repo.adminRejectShopRequest(req.id, notes: 'Too late');
      expect(req.status, ShopOnboardingStatus.approved);

      // Uppercase email account links to approved shop cleanly after restart
      final reEncoded = jsonEncode(repo.buildOperationalSnapshot().toJson());
      final snap = OperationalSnapshot.fromJson(jsonDecode(reEncoded) as Map<String, dynamic>);
      final user = snap.users.firstWhere((u) => u.account.email.toLowerCase() == 'owner@example.com');
      expect(user.ownedShopId, isNotNull);

      repo.dispose();
    });
  });
}
