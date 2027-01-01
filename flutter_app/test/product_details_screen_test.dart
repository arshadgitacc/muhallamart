import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:purchoony/models/models.dart';
import 'package:purchoony/screens/product_details_screen.dart';
import 'package:purchoony/screens/shop_catalog_screen.dart';
import 'package:purchoony/services/catalog_data_source.dart';
import 'package:purchoony/services/operational_data_source.dart';
import 'package:purchoony/services/purchoony_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryKeyValueStore kvStore;
  late PurchoonyRepository repo;
  late KiranaShop testShop;

  final testProduct = MasterProduct(
    id: 'prod-fortune-oil-1l',
    slug: 'fortune-sunflower-oil-1l',
    name: 'Fortune Sunlite Refined Sunflower Oil',
    brand: 'Fortune',
    category: 'Oils & Ghee',
    packSize: '1 L',
    mrp: 180,
    defaultPrice: 165,
    contents: 'Pure refined sunflower oil fortified with vitamins A and D.',
    tagline: 'Light and healthy cooking oil',
    ingredients: 'Refined Sunflower Oil, Vitamin A, Vitamin D',
    barcode: '8906007281923',
    sku: 'SKU-FORT-SUN-1L',
    netWeightValue: 1,
    netWeightUnit: 'L',
    isVeg: true,
    badge: 'Popular',
    isActive: true,
    isLiveCatalogItem: true,
  );

  setUp(() async {
    kvStore = InMemoryKeyValueStore();
    repo = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: kvStore),
      autoLoadLiveCatalog: false,
    );
    await repo.initialize();
    repo.masterProducts.add(testProduct);
    testShop = repo.registerShop(
      name: 'Shree Ganesh Kirana Store',
      ownerName: 'Ganesh Kumar',
      phone: '9876543210',
      area: 'Adarsh Colony',
      streetLandmark: 'Opposite Community Hall',
      openTime: '7:00 AM',
      closeTime: '10:00 PM',
      minOrderAmount: 50,
      categories: const ['Oils & Ghee'],
    );
    repo.updateStockItem(
      shopId: testShop.id,
      productId: testProduct.id,
      price: 160,
      isStocked: true,
    );
  });

  tearDown(() {
    repo.dispose();
  });

  Widget buildTestApp(Widget child) {
    return MaterialApp(
      home: child,
    );
  }

  testWidgets('ProductDetailsScreen displays rich product information and shop-specific pricing',
      (WidgetTester tester) async {
    final inventoryItem = ShopInventoryItem(
      shopId: testShop.id,
      product: testProduct,
      price: 160, // Shop discounted price vs MRP 180
      isStocked: true,
    );

    await tester.pumpWidget(
      buildTestApp(
        ProductDetailsScreen(
          repo: repo,
          shop: testShop,
          item: inventoryItem,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Shree Ganesh Kirana Store'),
      250,
      scrollable: find.byType(Scrollable).first,
    );

    // Verify product name and brand
    expect(find.text('Fortune Sunlite Refined Sunflower Oil'), findsWidgets);
    expect(find.text('Fortune'), findsOneWidget);
    expect(find.text('Oils & Ghee'), findsOneWidget);

    // Verify pack size and tagline
    expect(find.text('1 L'), findsWidgets);
    expect(find.text('Light and healthy cooking oil'), findsOneWidget);

    // Verify shop selling price (₹160) and MRP strikethrough (₹180)
    expect(find.text('₹160'), findsWidgets);
    expect(find.text('₹180'), findsOneWidget);
    expect(find.text('₹20 OFF (11%)'), findsOneWidget);

    // Verify shop name and availability
    expect(find.text('Shree Ganesh Kirana Store'), findsOneWidget);
    expect(find.text('In Stock for Delivery'), findsOneWidget);

    // Verify ingredients and description
    await tester.scrollUntilVisible(
      find.text('Refined Sunflower Oil, Vitamin A, Vitamin D'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Refined Sunflower Oil, Vitamin A, Vitamin D'), findsOneWidget);
    expect(find.text('Pure refined sunflower oil fortified with vitamins A and D.'), findsOneWidget);

    // Verify specifications
    await tester.scrollUntilVisible(
      find.text('8906007281923'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('8906007281923'), findsOneWidget);
    expect(find.text('SKU-FORT-SUN-1L'), findsOneWidget);
    expect(find.text('Vegetarian'), findsOneWidget);
  });

  testWidgets('ProductDetailsScreen handles Add to Cart and quantity stepper interactions',
      (WidgetTester tester) async {
    final inventoryItem = ShopInventoryItem(
      shopId: testShop.id,
      product: testProduct,
      price: 160,
      isStocked: true,
    );

    await tester.pumpWidget(
      buildTestApp(
        ProductDetailsScreen(
          repo: repo,
          shop: testShop,
          item: inventoryItem,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Initially 0 in cart, button shows "Add to Shree Ganesh Kirana Store Cart · ₹160"
    expect(find.textContaining('Add to Shree Ganesh Kirana Store Cart'), findsOneWidget);
    expect(repo.cartItemCountForShop(testShop.id), 0);

    // Tap Add to Cart
    await tester.tap(find.textContaining('Add to Shree Ganesh Kirana Store Cart'));
    await tester.pumpAndSettle();

    // Verify cart updated to 1
    expect(repo.cartItemCountForShop(testShop.id), 1);
    expect(repo.cartTotalForShop(testShop.id), 160);
    expect(find.text('1 in cart'), findsOneWidget);
    expect(find.textContaining('View Cart (₹160)'), findsOneWidget);

    // Tap '+' on stepper
    await tester.tap(find.byTooltip('Increase quantity'));
    await tester.pumpAndSettle();

    expect(repo.cartItemCountForShop(testShop.id), 2);
    expect(repo.cartTotalForShop(testShop.id), 320);
    expect(find.text('2 in cart'), findsOneWidget);

    // Tap '-' on stepper
    await tester.tap(find.byTooltip('Decrease quantity'));
    await tester.pumpAndSettle();

    expect(repo.cartItemCountForShop(testShop.id), 1);
    expect(find.text('1 in cart'), findsOneWidget);

    // Tap '-' again to remove from cart
    await tester.tap(find.byTooltip('Decrease quantity'));
    await tester.pumpAndSettle();

    expect(repo.cartItemCountForShop(testShop.id), 0);
    expect(find.textContaining('Add to Shree Ganesh Kirana Store Cart'), findsOneWidget);
  });

  testWidgets('ProductDetailsScreen displays unavailable state when item is out of stock',
      (WidgetTester tester) async {
    repo.updateStockItem(
      shopId: testShop.id,
      productId: testProduct.id,
      isStocked: false,
    );
    final outOfStockItem = ShopInventoryItem(
      shopId: testShop.id,
      product: testProduct,
      price: 160,
      isStocked: false,
    );

    await tester.pumpWidget(
      buildTestApp(
        ProductDetailsScreen(
          repo: repo,
          shop: testShop,
          item: outOfStockItem,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Currently Unavailable'),
      250,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('Currently Unavailable'), findsOneWidget);
    expect(find.text('Not stocked at this kirana store'), findsOneWidget);
    expect(find.text('Unavailable at this Kirana Store'), findsOneWidget);

    // Verify Add to Cart is not clickable
    final button = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Unavailable at this Kirana Store'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('Navigation from ShopCatalogScreen opens ProductDetailsScreen on card tap',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      buildTestApp(
        ShopCatalogScreen(
          repo: repo,
          shop: repo.shops.first,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap on first product row (not on Add button)
    final firstCard = find.byType(Card).first;
    expect(firstCard, findsOneWidget);

    await tester.tap(firstCard);
    await tester.pumpAndSettle();

    // Verify ProductDetailsScreen is shown
    expect(find.byType(ProductDetailsScreen), findsOneWidget);

    // Tap Back button in AppBar
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // Verify returned to ShopCatalogScreen
    expect(find.byType(ShopCatalogScreen), findsOneWidget);
  });
}
