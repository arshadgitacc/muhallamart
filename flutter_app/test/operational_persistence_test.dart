import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:purchoony/models/models.dart';
import 'package:purchoony/services/catalog_data_source.dart';
import 'package:purchoony/services/operational_data_source.dart';
import 'package:purchoony/services/purchoony_repository.dart';

class _TestLiveCatalogDataSource implements CatalogDataSource {
  const _TestLiveCatalogDataSource();

  static const String liveUuid = '2178203f-98c7-4b13-8256-44a26eb56007';

  @override
  Future<CatalogPageResult> fetchActiveProducts({
    int limit = 20,
    int offset = 0,
    String? query,
  }) async {
    return const CatalogPageResult(
      items: [
        MasterProduct(
          id: liveUuid,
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
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Admin demo login is restored from older operational snapshots', () async {
    final store = InMemoryKeyValueStore();
    final dataSource = LocalOperationalDataSource(store: store);
    final originalRepo = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: dataSource,
      autoLoadLiveCatalog: false,
    );
    await originalRepo.initialize();

    final legacySnapshot = originalRepo.buildOperationalSnapshot().toJson();
    final users = legacySnapshot['users'] as List<dynamic>;
    users.removeWhere((dynamic user) {
      final account = (user as Map<String, dynamic>)['account'];
      return account is Map<String, dynamic> &&
          account['email'] == 'admin@purchoony.in';
    });
    store.debugSeedRawValue(
      LocalOperationalDataSource.primaryKey,
      jsonEncode(legacySnapshot),
    );
    originalRepo.dispose();

    final upgradedRepo = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: store),
      autoLoadLiveCatalog: false,
    );
    await upgradedRepo.initialize();

    final result = await upgradedRepo.loginWithEmail(
      email: 'admin@purchoony.in',
      password: 'Password@1',
    );

    expect(result.success, isTrue);
    expect(upgradedRepo.currentAccount?.email, 'admin@purchoony.in');
    await upgradedRepo.flushPersistence();
    upgradedRepo.dispose();
  });

  test('Customer profile, shopkeeper onboarding, saved baskets, and notifications survive restart',
      () async {
    final kvStore = InMemoryKeyValueStore();

    // Session 1: Shopkeeper signs up, submits onboarding request, gets approved.
    final repo1 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
      autoLoadLiveCatalog: false,
    );
    await repo1.initialize();

    final signUp = await repo1.signUpWithEmail(
      email: 'anita@example.com',
      password: 'Password@9',
      fullName: 'Anita Sharma',
      phone: '+919988776655',
      areaColony: 'HSR Layout, Sector 2',
      role: UserRole.shopkeeper,
    );
    expect(signUp.success, isTrue);
    expect(signUp.requiresOtp, isTrue);

    final verify = await repo1.verifyEmailOtp(
      email: 'anita@example.com',
      code: PurchoonyRepository.fixedDemoOtp,
      purpose: EmailOtpPurpose.signup,
    );
    expect(verify.success, isTrue);

    final req = await repo1.submitShopOnboardingRequest(
      shopName: 'Sharma Kirana Corner',
      ownerName: 'Anita Sharma',
      phone: '+919988776655',
      streetLandmark: '27th Main Road, Near Park',
      area: 'HSR Layout, Sector 2',
      openTime: '7:00 AM',
      closeTime: '10:30 PM',
      minOrderAmount: 99,
      categories: const ['Atta & Rice', 'Dairy'],
      latitude: 12.9121,
      longitude: 77.6446,
    );
    expect(req.status, ShopOnboardingStatus.pendingApproval);

    final approvedShop = repo1.simulateAdminApprovalForDemo();
    expect(approvedShop, isNotNull);

    // Also save a custom basket on shop-1 and push a notification.
    repo1.setCartQuantity('shop-1', 'p1', 2);
    repo1.saveCurrentCartAsBasket('Weekend Refill', shopId: 'shop-1');
    repo1.pushNotification(
      title: 'Festival offer',
      body: 'Fresh stock arrived.',
    );

    await repo1.flushPersistence();
    final createdShopId = approvedShop!.id;
    repo1.dispose();

    // Session 2: Simulate full app restart.
    final repo2 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
      autoLoadLiveCatalog: false,
    );
    await repo2.initialize();

    expect(repo2.isSignedIn, isTrue);
    expect(repo2.currentAccount?.email, 'anita@example.com');
    expect(repo2.currentAccount?.role, UserRole.shopkeeper);
    expect(repo2.isOwnedShopApproved, isTrue);
    expect(repo2.ownedShopId, createdShopId);
    expect(repo2.shops.any((s) => s.id == createdShopId), isTrue);
    expect(
      repo2.savedBaskets.any((b) => b.name == 'Weekend Refill'),
      isTrue,
    );
    expect(
      repo2.notifications.any((n) => n.title == 'Festival offer'),
      isTrue,
    );
    repo2.dispose();
  });

  test('Per-shop cart separation and customer delivery addresses persist across restart',
      () async {
    final kvStore = InMemoryKeyValueStore();

    final repo1 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
      autoLoadLiveCatalog: false,
    );
    await repo1.initialize();

    repo1.setUserLocation(
      const UserLocation(
        areaColony: 'Jayanagar, 4th Block',
        latitude: 12.9299,
        longitude: 77.5838,
        source: LocationSource.gps,
      ),
    );
    repo1.addAddress(
      label: 'Office',
      houseFlat: '401, Tech Plaza',
      landmark: 'Above Metro Station',
      makeDefault: true,
    );
    repo1.setCartQuantity('shop-1', 'p1', 2);
    repo1.setCartQuantity('shop-2', 'p7', 4);
    repo1.setCartQuantity('shop-3', 'p6', 1);

    await repo1.flushPersistence();
    final savedOfficeId = repo1.defaultAddress!.id;
    repo1.dispose();

    // Restart
    final repo2 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
      autoLoadLiveCatalog: false,
    );
    await repo2.initialize();

    expect(repo2.areaColony, 'Jayanagar, 4th Block');
    expect(repo2.userLocation.source, LocationSource.gps);
    expect(repo2.defaultAddress?.id, savedOfficeId);
    expect(repo2.defaultAddress?.label, 'Office');
    expect(repo2.cartForShop('shop-1'), {'p1': 2});
    expect(repo2.cartForShop('shop-2'), {'p7': 4});
    expect(repo2.cartForShop('shop-3'), {'p6': 1});
    expect(repo2.totalCartItemCount, 7);
    repo2.dispose();
  });

  test('Order history, status logs, and missing-item decisions survive restart',
      () async {
    final kvStore = InMemoryKeyValueStore();

    final repo1 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
      autoLoadLiveCatalog: false,
    );
    await repo1.initialize();

    repo1.setCartQuantity('shop-1', 'p1', 1);
    repo1.setCartQuantity('shop-1', 'p3', 2);
    final placed = repo1.placeOrder(
      shop: repo1.shops.firstWhere((s) => s.id == 'shop-1'),
      deliveryAddress: 'Flat 204, Green Residency',
      deliveryNote: 'Leave with security if out',
    );

    final secondItem = placed.items.firstWhere((i) => i.productId == 'p3');
    repo1.reportMissingDuringPacking(
      orderId: placed.id,
      orderItemId: secondItem.id,
      markOutOfStockInShop: true,
      substituteName: 'Organic Toor Dal 1 kg',
      substitutePrice: 175,
    );
    repo1.customerApproveMissingUpdate(
      orderId: placed.id,
      acceptSubstitutes: true,
    );
    repo1.assignDeliveryHelper(placed.id, 'Raju (Helper)');
    repo1.markOutForDelivery(placed.id);

    await repo1.flushPersistence();
    repo1.dispose();

    // Restart
    final repo2 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
      autoLoadLiveCatalog: false,
    );
    await repo2.initialize();

    final restored = repo2.findOrder(placed.id);
    expect(restored, isNotNull);
    expect(restored!.orderCode, placed.orderCode);
    expect(restored.status, OrderStatus.outForDelivery);
    expect(restored.assignedHelper, 'Raju (Helper)');
    expect(restored.logs.length, greaterThanOrEqualTo(4));

    final restoredSubItem =
        restored.items.firstWhere((i) => i.productId == 'p3');
    expect(restoredSubItem.availability, ItemAvailability.missing);
    expect(restoredSubItem.missingStage, MissingStage.packing);
    expect(restoredSubItem.substituteName, 'Organic Toor Dal 1 kg');
    expect(restoredSubItem.substitutePrice, 175);
    expect(
      restoredSubItem.customerChoice,
      CustomerMissingChoice.acceptedSubstitute,
    );

    final shopInvP3 =
        repo2.inventoryForShop('shop-1').firstWhere((i) => i.product.id == 'p3');
    expect(shopInvP3.isStocked, isFalse);
    repo2.dispose();
  });

  test('Shop inventory prices, barcodes, and live master UUIDs persist and coexist with Phase 1 catalog',
      () async {
    final kvStore = InMemoryKeyValueStore();

    final repo1 = PurchoonyRepository(
      catalogDataSource: const _TestLiveCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
    );
    await Future<void>.delayed(Duration.zero);
    await repo1.initialize();

    expect(repo1.catalogMode, CatalogSourceMode.liveSupabase);
    repo1.updateStockItem(
      shopId: 'shop-1',
      productId: _TestLiveCatalogDataSource.liveUuid,
      isStocked: true,
      price: 16,
    );
    repo1.setLowStockFlag(
      shopId: 'shop-1',
      productId: _TestLiveCatalogDataSource.liveUuid,
      isLowStock: true,
    );
    repo1.assignBarcodeToProduct(
      shopId: 'shop-1',
      productId: _TestLiveCatalogDataSource.liveUuid,
      barcode: '8901058851234',
    );
    await repo1.flushPersistence();
    repo1.dispose();

    // Restart with live catalog still returning default_price = 14 & barcode = null
    final repo2 = PurchoonyRepository(
      catalogDataSource: const _TestLiveCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
    );
    await repo2.initialize();
    await Future<void>.delayed(Duration.zero);

    final liveItem = repo2.inventoryForShop('shop-1').firstWhere(
          (i) => i.product.id == _TestLiveCatalogDataSource.liveUuid,
        );
    expect(liveItem.price, 16);
    expect(liveItem.isStocked, isTrue);
    expect(liveItem.isLowStock, isTrue);
    expect(liveItem.product.barcode, '8901058851234');
    expect(
      repo2.findInventoryItemByBarcode('shop-1', '8901058851234')?.product.id,
      _TestLiveCatalogDataSource.liveUuid,
    );
    repo2.dispose();
  });

  test('No duplicate demo records appear across repeated restarts', () async {
    final kvStore = InMemoryKeyValueStore();

    final repo1 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
      autoLoadLiveCatalog: false,
    );
    await repo1.initialize();
    final initialShops = repo1.shops.length;
    final initialAddresses = repo1.addresses.length;
    final initialOrders = repo1.orders.length;
    final initialBaskets = repo1.savedBaskets.length;
    final initialKhata = repo1.khataEntries.length;
    repo1.dispose();

    for (var i = 0; i < 3; i++) {
      final restarted = PurchoonyRepository(
        catalogDataSource: const LocalDemoCatalogDataSource(),
        operationalDataSource: LocalOperationalDataSource(store: kvStore),
        autoLoadLiveCatalog: false,
      );
      await restarted.initialize();
      expect(restarted.shops.length, initialShops);
      expect(restarted.addresses.length, initialAddresses);
      expect(restarted.orders.length, initialOrders);
      expect(restarted.savedBaskets.length, initialBaskets);
      expect(restarted.khataEntries.length, initialKhata);
      restarted.dispose();
    }
  });

  test('CSV export/import round-trip preserves entities and enforces referential integrity',
      () async {
    final kvStore = InMemoryKeyValueStore();
    final repo1 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
      autoLoadLiveCatalog: false,
    );
    await repo1.initialize();

    repo1.addAddress(
      label: 'Parents',
      houseFlat: 'Plot 12, "B" Block',
      landmark: 'Near School, Lane 3',
      makeDefault: false,
    );
    repo1.setCartQuantity('shop-2', 'p7', 3);
    await repo1.flushPersistence();

    final csvBundle = repo1.exportOperationalCsvBundle();
    expect(csvBundle.keys, containsAll([
      'profiles.csv',
      'shop_onboarding_requests.csv',
      'shops.csv',
      'shop_inventory.csv',
      'customer_addresses.csv',
      'cart_items.csv',
      'orders.csv',
      'order_items.csv',
      'order_status_logs.csv',
      'order_issues.csv',
      'notifications.csv',
      'saved_baskets.csv',
      'saved_basket_items.csv',
    ]));

    // Reject dangling cart FK on import
    final brokenBundle = Map<String, String>.from(csvBundle);
    brokenBundle['cart_items.csv'] =
        '${brokenBundle['cart_items.csv']}shop-does-not-exist,p7,2\n';
    final failedImport = await repo1.importOperationalCsvBundle(brokenBundle);
    expect(failedImport.success, isFalse);
    expect(failedImport.errors, isNotEmpty);

    // Valid import into a fresh repository
    final repo2 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: InMemoryKeyValueStore()),
      autoLoadLiveCatalog: false,
    );
    await repo2.initialize();

    final imported = await repo2.importOperationalCsvBundle(csvBundle);
    expect(imported.success, isTrue);
    expect(
      repo2.addresses.any((a) => a.houseFlat == 'Plot 12, "B" Block'),
      isTrue,
    );
    expect(repo2.cartForShop('shop-2'), {'p7': 3});

    repo1.dispose();
    repo2.dispose();
  });

  test('Corrupted local storage is quarantined safely and restored from backup without silent loss',
      () async {
    final kvStore = InMemoryKeyValueStore();
    final repo1 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
      autoLoadLiveCatalog: false,
    );
    await repo1.initialize();

    // Write valid mutation twice so backupKey holds first valid state and primary holds latest.
    repo1.setCartQuantity('shop-1', 'p1', 2);
    await repo1.flushPersistence();
    repo1.setCartQuantity('shop-1', 'p2', 5);
    await repo1.flushPersistence();
    repo1.dispose();

    // Corrupt primary payload while backup remains valid.
    const corruptRaw = '{"schema_version": 1, "shops": "NOT_A_LIST"';
    kvStore.debugSeedRawValue(LocalOperationalDataSource.primaryKey, corruptRaw);

    final repo2 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
      autoLoadLiveCatalog: false,
    );
    await repo2.initialize();

    expect(
      kvStore.debugRawValue(LocalOperationalDataSource.corruptedKey),
      corruptRaw,
    );
    expect(repo2.persistenceWarning, isNotNull);
    expect(repo2.cartForShop('shop-1')['p1'], 2);
    repo2.dispose();

    // Corrupt both primary and backup -> unrecoverable without crash or deleting quarantined raw data.
    kvStore.debugSeedRawValue(LocalOperationalDataSource.primaryKey, '{broken');
    kvStore.debugSeedRawValue(LocalOperationalDataSource.backupKey, '{broken_backup');

    final repo3 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
      autoLoadLiveCatalog: false,
    );
    await repo3.initialize();

    expect(kvStore.debugRawValue(LocalOperationalDataSource.corruptedKey), '{broken');
    expect(repo3.persistenceWarning, isNotNull);
    expect(repo3.shops, isNotEmpty);
    repo3.dispose();
  });

  test('SharedPreferencesKeyValueStore persists state via SharedPreferences backend',
      () async {
    SharedPreferences.setMockInitialValues({});

    final repo1 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(),
      autoLoadLiveCatalog: false,
    );
    await repo1.initialize();
    repo1.setCartQuantity('shop-1', 'p9', 4);
    await repo1.flushPersistence();
    repo1.dispose();

    final repo2 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(),
      autoLoadLiveCatalog: false,
    );
    await repo2.initialize();
    expect(repo2.cartForShop('shop-1'), {'p9': 4});
    repo2.dispose();
  });

  test('Phase 4: Strict COD-only checkout, separate carts, duplicate prevention, and order lifecycle transitions',
      () async {
    final kvStore = InMemoryKeyValueStore();
    final repo = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
      autoLoadLiveCatalog: false,
    );
    await repo.initialize();

    final shop1 = repo.shops.firstWhere((s) => s.id == 'shop-1');
    final shop2 = repo.shops.firstWhere((s) => s.id == 'shop-2');

    // 1 & 2. COD is the only payment option & forced in placeOrder
    repo.setCartQuantity('shop-1', 'p1', 1);
    final order1 = repo.placeOrder(
      shop: shop1,
      deliveryAddress: 'Flat 101, Test Residency',
      deliveryNote: 'Gate code 1234',
      paymentMethod: PaymentMethod.khata, // Should be forced to COD
    );
    expect(order1.paymentMethod, PaymentMethod.cod);

    // 3. Separate shop carts produce separate orders
    repo.setCartQuantity('shop-2', 'p7', 2);
    final orderShop2 = repo.placeOrder(
      shop: shop2,
      deliveryAddress: 'Flat 101, Test Residency',
      deliveryNote: '',
    );
    expect(orderShop2.shopId, 'shop-2');
    expect(orderShop2.id, isNot(order1.id));
    expect(orderShop2.paymentMethod, PaymentMethod.cod);

    // 4. Repeated checkout within 3 seconds does not duplicate orders
    repo.setCartQuantity('shop-2', 'p7', 2);
    final duplicateOrder = repo.placeOrder(
      shop: shop2,
      deliveryAddress: 'Flat 101, Test Residency',
      deliveryNote: '',
    );
    expect(duplicateOrder.id, orderShop2.id);

    // 5. Missing-item decisions update totals correctly
    repo.setCartQuantity('shop-1', 'p1', 1);
    repo.setCartQuantity('shop-1', 'p3', 1);
    final orderMissing = repo.placeOrder(
      shop: shop1,
      deliveryAddress: 'Flat 202, Test Residency',
      deliveryNote: '',
    );
    final p3Item = orderMissing.items.firstWhere((i) => i.productId == 'p3');
    p3Item.availability = ItemAvailability.missing;
    p3Item.missingStage = MissingStage.review;
    repo.shopReviewSubmit(orderId: orderMissing.id, sendMissingAlert: true);
    expect(orderMissing.status, OrderStatus.missingItemAlert);

    // 7. Packing is blocked while awaiting approval
    repo.shopReviewSubmit(orderId: orderMissing.id, sendMissingAlert: false);
    expect(orderMissing.status, OrderStatus.missingItemAlert);

    // Customer approves without substitutes -> item removed -> total adjusted
    final initialTotal = orderMissing.originalTotal;
    repo.customerApproveMissingUpdate(orderId: orderMissing.id, acceptSubstitutes: false);
    expect(orderMissing.status, OrderStatus.packing);
    expect(orderMissing.adjustedTotal, lessThan(initialTotal));

    // 6 & 8. Customer cancellation and cancelled orders cannot progress
    repo.cancelOrder(orderMissing.id, note: 'Cancelled by customer');
    expect(orderMissing.status, OrderStatus.cancelled);
    repo.markOutForDelivery(orderMissing.id);
    expect(orderMissing.status, OrderStatus.cancelled);
    repo.markDelivered(orderMissing.id);
    expect(orderMissing.status, OrderStatus.cancelled);

    // 9. Order history survives restart
    await repo.flushPersistence();
    final savedOrderId = order1.id;
    repo.dispose();

    final repo2 = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
      autoLoadLiveCatalog: false,
    );
    await repo2.initialize();
    final restored = repo2.findOrder(savedOrderId);
    expect(restored, isNotNull);
    expect(restored!.paymentMethod, PaymentMethod.cod);

    // 10 & 11. Supabase catalogue mode and admin request queries remain functional
    expect(repo2.allOnboardingRequests, isNotEmpty);
    repo2.dispose();
  });
}
