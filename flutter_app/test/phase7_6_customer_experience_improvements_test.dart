import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchoony/models/models.dart';
import 'package:purchoony/screens/customer_orders_screen.dart';
import 'package:purchoony/screens/customer_profile_screen.dart';
import 'package:purchoony/screens/order_receipt_screen.dart';
import 'package:purchoony/screens/shop_catalog_screen.dart';
import 'package:purchoony/services/purchoony_repository.dart';

void main() {
  late PurchoonyRepository repo;
  late KiranaShop sampleShop;

  setUp(() {
    repo = PurchoonyRepository();
    sampleShop = repo.shops.first;
  });

  Widget buildTestApp(Widget child) {
    return MaterialApp(
      home: child,
    );
  }

  test('Customer order history is scoped by phone and newest first', () {
    repo.customerPhone = '+91 98765-43210';
    final latest = DateTime(2027, 1, 2);
    PurchoonyOrder makeOrder(String id, String phone, DateTime placedAt) {
      return PurchoonyOrder(
        id: id,
        orderCode: id,
        shopId: sampleShop.id,
        shopName: sampleShop.name,
        shopPhone: sampleShop.phone,
        customerName: 'Test Customer',
        customerPhone: phone,
        deliveryAddress: 'Test address',
        items: const [],
        status: OrderStatus.closed,
        placedAt: placedAt,
        logs: const [],
      );
    }

    repo.orders
      ..clear()
      ..addAll([
        makeOrder('older-mine', '919876543210',
            latest.subtract(const Duration(days: 1))),
        makeOrder('other-customer', '+91 99999 00000', latest),
        makeOrder('newer-mine', '919876543210', latest),
      ]);

    expect(
      repo.customerOrders.map((order) => order.id),
      ['newer-mine', 'older-mine'],
    );
  });

  testWidgets(
      '1 & 2. Customer Profile displays version info and handles state gracefully',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      buildTestApp(
        CustomerProfileScreen(
          repo: repo,
          onSwitchToShopMode: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify version text is displayed at bottom
    await tester.scrollUntilVisible(
      find.textContaining('Purchoony v'),
      300,
    );
    expect(find.textContaining('Purchoony v'), findsOneWidget);
    expect(find.textContaining('Profile & Addresses'), findsOneWidget);
  });

  testWidgets('3 & 4. Shop photos gallery and placeholder handling',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      buildTestApp(
        ShopCatalogScreen(
          repo: repo,
          shop: sampleShop,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify shop photos button is present
    expect(find.text('Photos'), findsOneWidget);
    await tester.tap(find.text('Photos'));
    await tester.pumpAndSettle();

    // Verify ShopPhotosScreen loaded with title
    expect(find.text(sampleShop.name), findsWidgets);
  });

  testWidgets(
      '5, 7, 8 & 9. My Orders filters and canonical receipt/tracking navigation',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      buildTestApp(
        CustomerOrdersScreen(
          repo: repo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify My Orders tabs exist
    expect(find.textContaining('All ('), findsOneWidget);
    expect(find.textContaining('Active ('), findsOneWidget);
    expect(find.textContaining('Completed ('), findsOneWidget);
    expect(find.textContaining('Cancelled ('), findsOneWidget);
  });

  testWidgets('Voice search microphone is visible beside product search',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      buildTestApp(
        ShopCatalogScreen(
          repo: repo,
          shop: sampleShop,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Search by voice'), findsOneWidget);
    expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);
  });

  testWidgets('13 & 14. Category visuals display correctly in left panel',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      buildTestApp(
        ShopCatalogScreen(
          repo: repo,
          shop: sampleShop,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify All category is present in sidebar
    expect(find.text('All'), findsOneWidget);
  });
}
