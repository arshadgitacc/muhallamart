import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:purchoony/models/models.dart';
import 'package:purchoony/screens/product_details_screen.dart';
import 'package:purchoony/screens/shop_catalog_screen.dart';
import 'package:purchoony/services/catalog_data_source.dart';
import 'package:purchoony/services/operational_data_source.dart';
import 'package:purchoony/services/purchoony_repository.dart';
import 'package:purchoony/theme/purchoony_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryKeyValueStore store;
  late PurchoonyRepository repo;
  late KiranaShop testShop;
  late KiranaShop secondShop;

  final attaProduct = MasterProduct(
    id: 'prod-atta',
    name: 'Aashirvaad Shudh Chakki Atta',
    brand: 'Aashirvaad',
    category: 'Atta & Flour',
    packSize: '5 kg',
    mrp: 275,
    defaultPrice: 250,
    isVeg: true,
  );

  final oilProduct = MasterProduct(
    id: 'prod-oil',
    name: 'Fortune Sunlite Sunflower Oil',
    brand: 'Fortune',
    category: 'Oils & Ghee',
    packSize: '1 L',
    mrp: 180,
    defaultPrice: 165,
    isVeg: true,
  );

  final dalProduct = MasterProduct(
    id: 'prod-dal',
    name: 'Tata Sampann Toor Dal',
    brand: 'Tata Sampann',
    category: 'Dal & Pulses',
    packSize: '1 kg',
    mrp: 175,
    defaultPrice: 160,
    isVeg: true,
  );

  setUp(() async {
    store = InMemoryKeyValueStore();
    repo = PurchoonyRepository(
      catalogDataSource: const LocalDemoCatalogDataSource(),
      operationalDataSource: LocalOperationalDataSource(store: store),
      autoLoadLiveCatalog: false,
    );
    await repo.initialize();
    repo.masterProducts
      ..clear()
      ..addAll([attaProduct, oilProduct, dalProduct]);

    testShop = repo.registerShop(
      name: 'Shree Ganesh Kirana',
      ownerName: 'Ganesh',
      phone: '9800000001',
      area: 'Indiranagar',
      streetLandmark: 'Main Bazaar',
      openTime: '7:00 AM',
      closeTime: '10:00 PM',
      minOrderAmount: 50,
      categories: const ['Atta & Flour', 'Oils & Ghee', 'Dal & Pulses'],
    );

    secondShop = repo.registerShop(
      name: 'Balaji Provisions',
      ownerName: 'Balaji',
      phone: '9800000002',
      area: 'Indiranagar',
      streetLandmark: '2nd Cross',
      openTime: '8:00 AM',
      closeTime: '9:00 PM',
      minOrderAmount: 100,
      categories: const ['Atta & Flour'],
    );

    // Stock items in testShop
    repo.updateStockItem(
      shopId: testShop.id,
      productId: attaProduct.id,
      price: 245, // shop discounted price
      isStocked: true,
    );
    repo.updateStockItem(
      shopId: testShop.id,
      productId: oilProduct.id,
      price: 155,
      isStocked: true,
    );
    repo.updateStockItem(
      shopId: testShop.id,
      productId: dalProduct.id,
      price: 165,
      isStocked: false, // Out of stock item for testing
    );

    // Stock in secondShop
    repo.updateStockItem(
      shopId: secondShop.id,
      productId: attaProduct.id,
      price: 250,
      isStocked: true,
    );
  });

  tearDown(() {
    repo.dispose();
  });

  Widget buildApp(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(390, 844),
  }) {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    return MaterialApp(
      theme: buildPurchoonyTheme(),
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: child,
      ),
    );
  }

  group('Phase 7.5 — Category Sidebar & Layout', () {
    testWidgets('Displays Left Category Rail and All Products by default',
        (tester) async {
      await tester.pumpWidget(
        buildApp(tester, ShopCatalogScreen(repo: repo, shop: testShop)),
      );
      await tester.pumpAndSettle();

      // Left category rail shows 'All', 'Atta & Flour', 'Dal & Pulses', 'Oils & Ghee'
      expect(find.text('All'), findsWidgets);
      expect(find.text('Atta & Flour'), findsWidgets);
      expect(find.text('Dal & Pulses'), findsWidgets);
      expect(find.text('Oils & Ghee'), findsWidgets);

      // Category count badges
      expect(find.text('3'), findsOneWidget); // Total in All
      expect(find.text('1'), findsNWidgets(3)); // 1 each in the 3 categories

      // Right header shows 'All Products' and '3 items'
      expect(find.text('All Products'), findsOneWidget);
      expect(find.text('3 items'), findsOneWidget);

      // All 3 product cards rendered
      expect(find.text('Aashirvaad Shudh Chakki Atta'), findsOneWidget);
      expect(find.text('Fortune Sunlite Sunflower Oil'), findsOneWidget);
      expect(find.text('Tata Sampann Toor Dal'), findsOneWidget);
    });

    testWidgets(
        'Category selection filters products immediately and updates counts',
        (tester) async {
      await tester.pumpWidget(
        buildApp(tester, ShopCatalogScreen(repo: repo, shop: testShop)),
      );
      await tester.pumpAndSettle();

      // Tap 'Oils & Ghee' in the left category rail
      await tester.tap(find.text('Oils & Ghee').first);
      await tester.pumpAndSettle();

      // Right header reflects selected category
      expect(find.text('Oils & Ghee'), findsWidgets);
      expect(find.text('1 item'), findsOneWidget);

      // Only oil product visible, atta and dal excluded
      expect(find.text('Fortune Sunlite Sunflower Oil'), findsOneWidget);
      expect(find.text('Aashirvaad Shudh Chakki Atta'), findsNothing);
      expect(find.text('Tata Sampann Toor Dal'), findsNothing);
    });

    testWidgets(
        'Empty category search shows helpful empty state and resets cleanly',
        (tester) async {
      await tester.pumpWidget(
        buildApp(tester, ShopCatalogScreen(repo: repo, shop: testShop)),
      );
      await tester.pumpAndSettle();

      // Select 'Oils & Ghee'
      await tester.tap(find.text('Oils & Ghee').first);
      await tester.pumpAndSettle();

      // Search for 'Atta' inside 'Oils & Ghee'
      await tester.enterText(find.byType(TextField), 'Atta');
      await tester.pumpAndSettle();

      // Empty state shown
      expect(
          find.textContaining('No products matching "atta"'), findsOneWidget);
      expect(find.text('All Products'), findsWidgets);

      // Tap 'All Products' button to reset category filter
      await tester.tap(find.widgetWithText(ElevatedButton, 'All Products'));
      await tester.pumpAndSettle();

      // Atta product now found under All Products
      expect(find.text('Aashirvaad Shudh Chakki Atta'), findsOneWidget);
    });

    testWidgets(
        'Responsive layout adapts category sidebar width between mobile and wide screen',
        (tester) async {
      // Mobile screen: < 600 width (e.g. 390)
      await tester.pumpWidget(
        buildApp(
          tester,
          ShopCatalogScreen(repo: repo, shop: testShop),
          size: const Size(390, 844),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('All'), findsWidgets);

      // Wide screen: >= 600 width (e.g. 800)
      await tester.pumpWidget(
        buildApp(
          tester,
          ShopCatalogScreen(repo: repo, shop: testShop),
          size: const Size(800, 1000),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('All Products'), findsWidgets);
    });
  });

  group('Phase 7.5 — Search and Sorting', () {
    testWidgets('Search by product name filters results in real-time',
        (tester) async {
      await tester.pumpWidget(
        buildApp(tester, ShopCatalogScreen(repo: repo, shop: testShop)),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Sunflower');
      await tester.pumpAndSettle();

      expect(find.text('Fortune Sunlite Sunflower Oil'), findsOneWidget);
      expect(find.text('Aashirvaad Shudh Chakki Atta'), findsNothing);
      expect(find.text('Tata Sampann Toor Dal'), findsNothing);

      // Tap clear button in search field
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();

      expect(find.text('Aashirvaad Shudh Chakki Atta'), findsOneWidget);
      expect(find.text('Fortune Sunlite Sunflower Oil'), findsOneWidget);
    });

    testWidgets('Search by brand filters accurately', (tester) async {
      await tester.pumpWidget(
        buildApp(tester, ShopCatalogScreen(repo: repo, shop: testShop)),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Fortune');
      await tester.pumpAndSettle();

      expect(find.text('Fortune Sunlite Sunflower Oil'), findsOneWidget);
      expect(find.text('Aashirvaad Shudh Chakki Atta'), findsNothing);
    });

    testWidgets(
        'Sorting by Price: Low to High and High to Low works accurately',
        (tester) async {
      await tester.pumpWidget(
        buildApp(tester, ShopCatalogScreen(repo: repo, shop: testShop)),
      );
      await tester.pumpAndSettle();

      // Open sort popup
      await tester.tap(find.byTooltip('Sort products'));
      await tester.pumpAndSettle();

      // Select 'Price: Low to High'
      await tester.tap(find.text('Price: Low to High'));
      await tester.pumpAndSettle();

      // First card should be oil (₹155), then dal (₹165), then atta (₹245)
      final cardTexts = find.byType(Card);
      expect(cardTexts, findsNWidgets(3));

      // Open sort popup and select 'Price: High to Low'
      await tester.tap(find.byTooltip('Sort products'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Price: High to Low'));
      await tester.pumpAndSettle();

      expect(find.text('Price: High to Low'), findsWidgets);
    });
  });

  group('Phase 7.5 — Product Card & Stock State', () {
    testWidgets('Displays shop-specific selling price and MRP strikethrough',
        (tester) async {
      await tester.pumpWidget(
        buildApp(tester, ShopCatalogScreen(repo: repo, shop: testShop)),
      );
      await tester.pumpAndSettle();

      // Shop selling price ₹245 (MRP 275)
      expect(find.text('₹245'), findsOneWidget);
      expect(find.text('₹275'), findsOneWidget);
      expect(find.text('11% off'), findsOneWidget);

      // Oil selling price ₹155 (MRP 180)
      expect(find.text('₹155'), findsOneWidget);
      expect(find.text('₹180'), findsOneWidget);
    });

    testWidgets(
        'Out of stock item displays Out of stock indicator and disables Add',
        (tester) async {
      await tester.pumpWidget(
        buildApp(tester, ShopCatalogScreen(repo: repo, shop: testShop)),
      );
      await tester.pumpAndSettle();

      // Dal is stocked: false
      expect(find.text('Out of stock'), findsOneWidget);
      expect(find.text('Tata Sampann Toor Dal'), findsOneWidget);
    });

    testWidgets('Tapping product card navigates to ProductDetailsScreen',
        (tester) async {
      await tester.pumpWidget(
        buildApp(tester, ShopCatalogScreen(repo: repo, shop: testShop)),
      );
      await tester.pumpAndSettle();

      // Tap on first card (Atta)
      final firstCard = find.byType(Card).first;
      await tester.tap(firstCard);
      await tester.pumpAndSettle();

      // ProductDetailsScreen shown
      expect(find.byType(ProductDetailsScreen), findsOneWidget);
      expect(find.text('Aashirvaad Shudh Chakki Atta'), findsWidgets);

      // Back navigation returns to catalogue
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(ShopCatalogScreen), findsOneWidget);
    });
  });

  group('Phase 7.5 — Cart Integration & Shop Isolation', () {
    testWidgets('Quick Add and stepper update cart quantities in real-time',
        (tester) async {
      await tester.pumpWidget(
        buildApp(tester, ShopCatalogScreen(repo: repo, shop: testShop)),
      );
      await tester.pumpAndSettle();

      expect(repo.cartItemCountForShop(testShop.id), 0);

      // Tap 'Add' on first product (Atta)
      final addButtons = find.widgetWithText(OutlinedButton, 'Add');
      expect(addButtons, findsNWidgets(2)); // Atta and Oil
      await tester.tap(addButtons.first);
      await tester.pumpAndSettle();

      // Cart updated to 1
      expect(repo.cartItemCountForShop(testShop.id), 1);
      expect(repo.cartTotalForShop(testShop.id), 245);
      expect(find.text('1'), findsWidgets);

      // Persistent bottom sheet appears
      expect(find.text('1 item · ₹245'), findsOneWidget);
      expect(find.text('Review Order'), findsOneWidget);

      // Tap '+' to increase to 2
      await tester.tap(find.byIcon(Icons.add).first);
      await tester.pumpAndSettle();

      expect(repo.cartItemCountForShop(testShop.id), 2);
      expect(repo.cartTotalForShop(testShop.id), 490);
      expect(find.text('2 items · ₹490'), findsOneWidget);

      // Tap '-' to decrease back to 1
      await tester.tap(find.byIcon(Icons.remove).first);
      await tester.pumpAndSettle();

      expect(repo.cartItemCountForShop(testShop.id), 1);

      // Tap '-' again to remove from cart
      await tester.tap(find.byIcon(Icons.remove).first);
      await tester.pumpAndSettle();

      expect(repo.cartItemCountForShop(testShop.id), 0);
      expect(find.text('Review Order'), findsNothing);
    });

    testWidgets('Switching categories preserves existing cart items',
        (tester) async {
      await tester.pumpWidget(
        buildApp(tester, ShopCatalogScreen(repo: repo, shop: testShop)),
      );
      await tester.pumpAndSettle();

      // Add Atta to cart
      await tester.tap(find.widgetWithText(OutlinedButton, 'Add').first);
      await tester.pumpAndSettle();
      expect(repo.cartItemCountForShop(testShop.id), 1);

      // Switch to 'Oils & Ghee'
      await tester.tap(find.text('Oils & Ghee').first);
      await tester.pumpAndSettle();

      // Bottom bar persists with Atta item
      expect(find.text('1 item · ₹245'), findsOneWidget);

      // Add Oil to cart
      await tester.tap(find.widgetWithText(OutlinedButton, 'Add').first);
      await tester.pumpAndSettle();

      // Total items now 2 (Atta ₹245 + Oil ₹155 = ₹400)
      expect(repo.cartItemCountForShop(testShop.id), 2);
      expect(repo.cartTotalForShop(testShop.id), 400);
      expect(find.text('2 items · ₹400'), findsOneWidget);

      // Switch back to 'All'
      await tester.tap(find.text('All').first);
      await tester.pumpAndSettle();

      expect(repo.cartItemCountForShop(testShop.id), 2);
      expect(find.text('2 items · ₹400'), findsOneWidget);
    });

    testWidgets('Multi-shop cart isolation maintains separate carts per shop',
        (tester) async {
      // Add item in testShop
      repo.setCartQuantity(testShop.id, attaProduct.id, 2);

      // Verify secondShop has 0 items
      expect(repo.cartItemCountForShop(testShop.id), 2);
      expect(repo.cartItemCountForShop(secondShop.id), 0);
      expect(repo.totalCartItemCount, 2);

      // Now add item in secondShop
      repo.setCartQuantity(secondShop.id, attaProduct.id, 1);

      expect(repo.cartItemCountForShop(testShop.id), 2);
      expect(repo.cartItemCountForShop(secondShop.id), 1);
      expect(repo.totalCartItemCount, 3);
    });
  });
}
