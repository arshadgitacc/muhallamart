import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:purchoony/models/models.dart';
import 'package:purchoony/screens/shop_cash_history_screen.dart';
import 'package:purchoony/screens/shopkeeper_order_detail_screen.dart';
import 'package:purchoony/screens/shopkeeper_orders_screen.dart';
import 'package:purchoony/services/catalog_data_source.dart';
import 'package:purchoony/services/operational_data_source.dart';
import 'package:purchoony/services/purchoony_repository.dart';
import 'package:purchoony/theme/purchoony_theme.dart';

Future<PurchoonyRepository> _createTestRepo({
  InMemoryKeyValueStore? store,
}) async {
  final repo = PurchoonyRepository(
    catalogDataSource: const LocalDemoCatalogDataSource(),
    operationalDataSource: LocalOperationalDataSource(
      store: store ?? InMemoryKeyValueStore(),
    ),
    autoLoadLiveCatalog: false,
  );
  await repo.initialize();
  return repo;
}

PurchoonyOrder _makeOrder({
  required String id,
  required String orderCode,
  required String shopId,
  required String customerName,
  required OrderStatus status,
  required DateTime placedAt,
  PaymentMethod paymentMethod = PaymentMethod.cod,
  bool cashCollected = false,
  int? deliveryRating,
  DateTime? deliveredAt,
  DateTime? closedAt,
  List<OrderItem>? items,
  List<OrderStatusLog>? logs,
}) {
  return PurchoonyOrder(
    id: id,
    orderCode: orderCode,
    shopId: shopId,
    shopName: shopId == 'shop-1' ? 'Shree Ganesh Kirana' : 'Other Kirana',
    shopPhone: '9800000001',
    customerName: customerName,
    customerPhone: '9800000099',
    deliveryAddress: '12 Main Road, Indiranagar',
    items: items ??
        [
          OrderItem(
            id: '$id-item-1',
            productId: 'p1',
            productName: 'Aashirvaad Atta',
            packSize: '5 kg',
            unitPrice: 250,
            quantity: 1,
            availability: ItemAvailability.available,
          ),
        ],
    status: status,
    placedAt: placedAt,
    deliveredAt: deliveredAt,
    closedAt: closedAt,
    deliveryRating: deliveryRating,
    paymentMethod: paymentMethod,
    cashCollected: cashCollected,
    logs: logs ??
        [
          OrderStatusLog(
            status: status,
            note: 'Order set to ${status.label}',
            timestamp: placedAt,
          ),
        ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 7.3 — Shopkeeper Order Scoping & Filtering', () {
    test(
        'ordersForShop includes all statuses of active shop and excludes other shops',
        () async {
      final repo = await _createTestRepo();
      repo.activeShopId = 'shop-1';
      final base = DateTime(2027, 1, 10, 10, 0);
      repo.orders
        ..clear()
        ..addAll([
          _makeOrder(
            id: 'o-placed',
            orderCode: 'PC-2001',
            shopId: 'shop-1',
            customerName: 'Asha',
            status: OrderStatus.placed,
            placedAt: base,
          ),
          _makeOrder(
            id: 'o-closed',
            orderCode: 'PC-2002',
            shopId: 'shop-1',
            customerName: 'Bharat',
            status: OrderStatus.closed,
            placedAt: base.add(const Duration(minutes: 10)),
            closedAt: base.add(const Duration(minutes: 40)),
          ),
          _makeOrder(
            id: 'o-cancelled',
            orderCode: 'PC-2003',
            shopId: 'shop-1',
            customerName: 'Chitra',
            status: OrderStatus.cancelled,
            placedAt: base.add(const Duration(minutes: 20)),
          ),
          _makeOrder(
            id: 'o-other',
            orderCode: 'PC-2004',
            shopId: 'shop-2',
            customerName: 'Deepak',
            status: OrderStatus.placed,
            placedAt: base.add(const Duration(minutes: 30)),
          ),
        ]);

      final shop1Orders = repo.ordersForShop('shop-1');
      expect(shop1Orders.map((o) => o.id).toList(), [
        'o-cancelled',
        'o-closed',
        'o-placed',
      ]);
      expect(shop1Orders.any((o) => o.shopId == 'shop-2'), isFalse);
    });

    test(
        'All filters, individual OrderStatus filters, and counts work without mutating orders',
        () async {
      final repo = await _createTestRepo();
      repo.activeShopId = 'shop-1';
      final base = DateTime(2027, 1, 10, 9, 0);
      repo.orders
        ..clear()
        ..addAll([
          _makeOrder(
              id: 'o-1',
              orderCode: 'PC-3001',
              shopId: 'shop-1',
              customerName: 'C1',
              status: OrderStatus.placed,
              placedAt: base),
          _makeOrder(
              id: 'o-2',
              orderCode: 'PC-3002',
              shopId: 'shop-1',
              customerName: 'C2',
              status: OrderStatus.reviewing,
              placedAt: base.add(const Duration(minutes: 1))),
          _makeOrder(
              id: 'o-3',
              orderCode: 'PC-3003',
              shopId: 'shop-1',
              customerName: 'C3',
              status: OrderStatus.missingItemAlert,
              placedAt: base.add(const Duration(minutes: 2))),
          _makeOrder(
              id: 'o-4',
              orderCode: 'PC-3004',
              shopId: 'shop-1',
              customerName: 'C4',
              status: OrderStatus.packing,
              placedAt: base.add(const Duration(minutes: 3))),
          _makeOrder(
              id: 'o-5',
              orderCode: 'PC-3005',
              shopId: 'shop-1',
              customerName: 'C5',
              status: OrderStatus.outForDelivery,
              placedAt: base.add(const Duration(minutes: 4))),
          _makeOrder(
              id: 'o-6',
              orderCode: 'PC-3006',
              shopId: 'shop-1',
              customerName: 'C6',
              status: OrderStatus.delivered,
              placedAt: base.add(const Duration(minutes: 5))),
          _makeOrder(
              id: 'o-7',
              orderCode: 'PC-3007',
              shopId: 'shop-1',
              customerName: 'C7',
              status: OrderStatus.closed,
              placedAt: base.add(const Duration(minutes: 6))),
          _makeOrder(
              id: 'o-8',
              orderCode: 'PC-3008',
              shopId: 'shop-1',
              customerName: 'C8',
              status: OrderStatus.cancelled,
              placedAt: base.add(const Duration(minutes: 7))),
          _makeOrder(
              id: 'o-other',
              orderCode: 'PC-3009',
              shopId: 'shop-2',
              customerName: 'Other',
              status: OrderStatus.closed,
              placedAt: base.add(const Duration(minutes: 8))),
        ]);

      final snapshotStatuses = {for (final o in repo.orders) o.id: o.status};
      final counts = repo.orderFilterCountsForShop('shop-1');

      expect(counts[ShopkeeperOrderFilter.all], 8);
      expect(counts[ShopkeeperOrderFilter.active], 6);
      expect(counts[ShopkeeperOrderFilter.closed], 1);
      expect(counts[ShopkeeperOrderFilter.cancelled], 1);
      expect(counts[ShopkeeperOrderFilter.placed], 1);
      expect(counts[ShopkeeperOrderFilter.reviewing], 1);
      expect(counts[ShopkeeperOrderFilter.missingItemAlert], 1);
      expect(counts[ShopkeeperOrderFilter.packing], 1);
      expect(counts[ShopkeeperOrderFilter.outForDelivery], 1);
      expect(counts[ShopkeeperOrderFilter.delivered], 1);

      expect(
          repo
              .filterOrdersForShop('shop-1', ShopkeeperOrderFilter.active)
              .length,
          6);
      expect(
          repo
              .filterOrdersForShop('shop-1', ShopkeeperOrderFilter.closed)
              .map((o) => o.id),
          ['o-7']);
      expect(
          repo
              .filterOrdersForShop('shop-1', ShopkeeperOrderFilter.cancelled)
              .map((o) => o.id),
          ['o-8']);
      expect(
          repo
              .filterOrdersForShop(
                  'shop-1', ShopkeeperOrderFilter.missingItemAlert)
              .map((o) => o.id),
          ['o-3']);
      expect(
          repo
              .filterOrdersForShop('shop-1', ShopkeeperOrderFilter.delivered)
              .map((o) => o.id),
          ['o-6']);

      // Verify filtering never mutates any order status.
      expect({for (final o in repo.orders) o.id: o.status}, snapshotStatuses);
    });
  });

  group('Phase 7.3 — Shop Income Summary Accuracy', () {
    test(
        'separates COD collected, uncollected COD, Khata, delivered, cancelled, and avoids double-counting',
        () async {
      final repo = await _createTestRepo();
      repo.activeShopId = 'shop-1';
      final now = DateTime(2027, 1, 10, 12, 0);

      final closedCodCollected = _makeOrder(
        id: 'inc-1',
        orderCode: 'PC-4001',
        shopId: 'shop-1',
        customerName: 'Ramesh',
        status: OrderStatus.closed,
        placedAt: now,
        paymentMethod: PaymentMethod.cod,
        cashCollected: true,
        items: [
          OrderItem(
            id: 'i1',
            productId: 'p1',
            productName: 'Atta',
            packSize: '5 kg',
            unitPrice: 250,
            quantity: 1,
            availability: ItemAvailability.available,
          ),
          // Removed missing item must not inflate total.
          OrderItem(
            id: 'i2',
            productId: 'p2',
            productName: 'Milk',
            packSize: '1 L',
            unitPrice: 60,
            quantity: 1,
            availability: ItemAvailability.missing,
            customerChoice: CustomerMissingChoice.removed,
          ),
        ],
      );

      final closedCodUncollected = _makeOrder(
        id: 'inc-2',
        orderCode: 'PC-4002',
        shopId: 'shop-1',
        customerName: 'Sita',
        status: OrderStatus.closed,
        placedAt: now,
        paymentMethod: PaymentMethod.cod,
        cashCollected: false,
        items: [
          OrderItem(
            id: 'i3',
            productId: 'p3',
            productName: 'Oil',
            packSize: '1 L',
            unitPrice: 150,
            quantity: 1,
            availability: ItemAvailability.missing,
            substituteName: 'Sunpure Oil 1 L',
            substitutePrice: 130,
            customerChoice: CustomerMissingChoice.acceptedSubstitute,
          ),
        ],
      );

      final closedKhata = _makeOrder(
        id: 'inc-3',
        orderCode: 'PC-4003',
        shopId: 'shop-1',
        customerName: 'Mohan',
        status: OrderStatus.closed,
        placedAt: now,
        paymentMethod: PaymentMethod.khata,
        cashCollected: false,
        items: [
          OrderItem(
            id: 'i4',
            productId: 'p4',
            productName: 'Rice',
            packSize: '1 kg',
            unitPrice: 80,
            quantity: 2,
            isLooseWeight: true,
            finalWeightKg: 2.5, // adjusted total = 200
            availability: ItemAvailability.available,
          ),
        ],
      );

      final deliveredUncollectedCod = _makeOrder(
        id: 'inc-4',
        orderCode: 'PC-4004',
        shopId: 'shop-1',
        customerName: 'Neha',
        status: OrderStatus.delivered,
        placedAt: now,
        paymentMethod: PaymentMethod.cod,
        cashCollected: false,
        items: [
          OrderItem(
            id: 'i5',
            productId: 'p5',
            productName: 'Dal',
            packSize: '1 kg',
            unitPrice: 120,
            quantity: 1,
            availability: ItemAvailability.available,
          ),
        ],
      );

      final outForDeliveryCollectedCod = _makeOrder(
        id: 'inc-5',
        orderCode: 'PC-4005',
        shopId: 'shop-1',
        customerName: 'Kiran',
        status: OrderStatus.outForDelivery,
        placedAt: now,
        paymentMethod: PaymentMethod.cod,
        cashCollected: true,
        items: [
          OrderItem(
            id: 'i6',
            productId: 'p6',
            productName: 'Sugar',
            packSize: '1 kg',
            unitPrice: 50,
            quantity: 1,
            availability: ItemAvailability.available,
          ),
        ],
      );

      final cancelledOrder = _makeOrder(
        id: 'inc-6',
        orderCode: 'PC-4006',
        shopId: 'shop-1',
        customerName: 'Pooja',
        status: OrderStatus.cancelled,
        placedAt: now,
        paymentMethod: PaymentMethod.cod,
        cashCollected: false,
        items: [
          OrderItem(
            id: 'i7',
            productId: 'p7',
            productName: 'Tea',
            packSize: '500 g',
            unitPrice: 400,
            quantity: 1,
            availability: ItemAvailability.available,
          ),
        ],
      );

      final otherShopClosed = _makeOrder(
        id: 'inc-other',
        orderCode: 'PC-4999',
        shopId: 'shop-2',
        customerName: 'Cross Shop',
        status: OrderStatus.closed,
        placedAt: now,
        paymentMethod: PaymentMethod.cod,
        cashCollected: true,
        items: [
          OrderItem(
            id: 'i8',
            productId: 'p8',
            productName: 'Salt',
            packSize: '1 kg',
            unitPrice: 999,
            quantity: 1,
            availability: ItemAvailability.available,
          ),
        ],
      );

      repo.orders
        ..clear()
        ..addAll([
          closedCodCollected,
          closedCodCollected, // duplicate entry to verify zero double-counting
          closedCodUncollected,
          closedKhata,
          deliveredUncollectedCod,
          outForDeliveryCollectedCod,
          cancelledOrder,
          otherShopClosed,
        ]);

      final summary = repo.shopIncomeSummary('shop-1');
      // Closed orders only: 250 + 130 + 200 = 580
      expect(summary.totalCompletedSales, 580);
      // Collected COD only (never uncollected COD): 250 (closed) + 50 (outForDelivery) = 300
      expect(summary.totalCodCashCollected, 300);
      // Khata credit kept strictly separate from COD
      expect(summary.totalKhataSales, 200);
      // Pending COD collection: 130 (closed uncollected) + 120 (delivered uncollected) = 250
      expect(summary.pendingCodCollection, 250);
      expect(summary.completedOrderCount, 3);
      expect(summary.cancelledOrderCount, 1);
      expect(summary.deliveredAwaitingClosureCount, 1);
      expect(summary.deliveredAwaitingClosureTotal, 120);
      expect(summary.totalOrdersCount, 6);
    });

    test('issuesForShop and issuesForOrder never leak cross-shop issues',
        () async {
      final repo = await _createTestRepo();
      repo.activeShopId = 'shop-1';
      final now = DateTime(2027, 1, 10, 12, 0);
      repo.orders
        ..clear()
        ..addAll([
          _makeOrder(
              id: 'o-s1',
              orderCode: 'PC-5001',
              shopId: 'shop-1',
              customerName: 'A',
              status: OrderStatus.closed,
              placedAt: now),
          _makeOrder(
              id: 'o-s2',
              orderCode: 'PC-5002',
              shopId: 'shop-2',
              customerName: 'B',
              status: OrderStatus.closed,
              placedAt: now),
        ]);
      repo.issues
        ..clear()
        ..addAll([
          OrderIssue(
              id: 'iss-1',
              orderId: 'o-s1',
              itemName: 'Atta',
              reason: IssueReason.damaged,
              note: 'Torn bag',
              createdAt: now),
          OrderIssue(
              id: 'iss-2',
              orderId: 'o-s2',
              itemName: 'Rice',
              reason: IssueReason.missing,
              note: 'Other shop',
              createdAt: now),
        ]);

      expect(repo.issuesForShop('shop-1').map((i) => i.id).toList(), ['iss-1']);
      expect(repo.issuesForOrder('o-s1').map((i) => i.id).toList(), ['iss-1']);
      expect(repo.issuesForOrder('o-s2').map((i) => i.id).toList(), ['iss-2']);
    });
  });

  group('Phase 7.3 — Persistence Across Restart', () {
    test(
        'order rating, cashCollected, and substitution details survive repository restart',
        () async {
      final store = InMemoryKeyValueStore();
      final repo1 = await _createTestRepo(store: store);
      repo1.activeShopId = 'shop-1';
      final now = DateTime(2027, 1, 10, 15, 0);

      repo1.orders.insert(
        0,
        _makeOrder(
          id: 'persist-1',
          orderCode: 'PC-6001',
          shopId: 'shop-1',
          customerName: 'Vikram',
          status: OrderStatus.delivered,
          placedAt: now,
          deliveredAt: now.add(const Duration(minutes: 25)),
          paymentMethod: PaymentMethod.cod,
          cashCollected: false,
          items: [
            OrderItem(
              id: 'pi-1',
              productId: 'p1',
              productName: 'Fortune Oil',
              packSize: '1 L',
              unitPrice: 150,
              quantity: 1,
              availability: ItemAvailability.missing,
              missingStage: MissingStage.packing,
              substituteName: 'Sunpure Oil 1 L',
              substitutePrice: 140,
              customerChoice: CustomerMissingChoice.acceptedSubstitute,
            ),
          ],
        ),
      );

      repo1.markHelperCashSettled('persist-1');
      repo1.customerCloseOrder('persist-1', rating: 4);
      await repo1.flushPersistence();

      final repo2 = await _createTestRepo(store: store);
      final restored = repo2.findOrder('persist-1');
      expect(restored, isNotNull);
      expect(restored!.status, OrderStatus.closed);
      expect(restored.cashCollected, isTrue);
      expect(restored.deliveryRating, 4);
      expect(restored.adjustedTotal, 140);
      expect(restored.items.first.substituteName, 'Sunpure Oil 1 L');
      expect(restored.items.first.customerChoice,
          CustomerMissingChoice.acceptedSubstitute);
    });
  });

  group('Phase 7.3 — Shopkeeper UI Widget Tests', () {
    testWidgets(
        'ShopkeeperOrdersScreen renders filters, empty state reset, and hides orderCode',
        (tester) async {
      final repo = await _createTestRepo();
      repo.activeShopId = 'shop-1';
      final now = DateTime(2027, 1, 10, 11, 0);
      repo.orders
        ..clear()
        ..add(
          _makeOrder(
            id: 'ui-1',
            orderCode: 'PC-9101',
            shopId: 'shop-1',
            customerName: 'Ananya',
            status: OrderStatus.closed,
            placedAt: now,
            closedAt: now.add(const Duration(minutes: 30)),
            deliveryRating: 5,
            cashCollected: true,
          ),
        );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildPurchoonyTheme(),
          home: Scaffold(body: ShopkeeperOrdersScreen(repo: repo)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ananya'), findsOneWidget);
      expect(find.textContaining('PC-'), findsNothing);
      expect(find.textContaining('9101'), findsNothing);
      expect(find.text('5/5'), findsOneWidget);
      expect(find.text('All (1)'), findsOneWidget);
      expect(find.text('Closed (1)'), findsOneWidget);
      expect(find.text('Cancelled (0)'), findsOneWidget);

      await tester.tap(find.text('Cancelled (0)'));
      await tester.pumpAndSettle();
      expect(find.text('No orders match this filter'), findsOneWidget);

      await tester.tap(find.text('Show All Orders'));
      await tester.pumpAndSettle();
      expect(find.text('Ananya'), findsOneWidget);
    });

    testWidgets(
        'ShopkeeperOrderDetailScreen blocks cross-shop access and keeps terminal orders read-only',
        (tester) async {
      final repo = await _createTestRepo();
      repo.activeShopId = 'shop-1';
      final now = DateTime(2027, 1, 10, 11, 0);
      repo.orders
        ..clear()
        ..addAll([
          _makeOrder(
            id: 'det-closed',
            orderCode: 'PC-9201',
            shopId: 'shop-1',
            customerName: 'Meera',
            status: OrderStatus.closed,
            placedAt: now,
            closedAt: now.add(const Duration(minutes: 30)),
            paymentMethod: PaymentMethod.cod,
            cashCollected: false,
            deliveryRating: 4,
            items: [
              OrderItem(
                id: 'di-1',
                productId: 'p1',
                productName: 'Sunflower Oil',
                packSize: '1 L',
                unitPrice: 150,
                quantity: 1,
                availability: ItemAvailability.missing,
                missingStage: MissingStage.review,
                substituteName: 'Groundnut Oil 1 L',
                substitutePrice: 165,
                customerChoice: CustomerMissingChoice.acceptedSubstitute,
              ),
            ],
          ),
          _makeOrder(
            id: 'det-other',
            orderCode: 'PC-9202',
            shopId: 'shop-2',
            customerName: 'Secret Customer',
            status: OrderStatus.placed,
            placedAt: now,
          ),
        ]);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildPurchoonyTheme(),
          home: ShopkeeperOrderDetailScreen(repo: repo, orderId: 'det-closed'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Meera'), findsWidgets);
      expect(find.text('Read-only'), findsOneWidget);
      expect(find.textContaining('Groundnut Oil 1 L'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('Rated 4/5'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Rated 4/5'), findsOneWidget);
      expect(find.text('Pending Collection'), findsOneWidget);
      expect(find.textContaining('PC-'), findsNothing);
      // Terminal order must have NO operational buttons.
      expect(find.textContaining('Mark COD Cash Collected'), findsNothing);
      expect(find.text('Cancel Order'), findsNothing);
      expect(find.text('Mark Delivered'), findsNothing);
      expect(find.text('Mark Out for Delivery'), findsNothing);

      // Cross-shop order must not be displayed.
      await tester.pumpWidget(
        MaterialApp(
          theme: buildPurchoonyTheme(),
          home: ShopkeeperOrderDetailScreen(repo: repo, orderId: 'det-other'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Order not found'), findsOneWidget);
      expect(find.text('Secret Customer'), findsNothing);
    });

    testWidgets(
        'ShopCashHistoryScreen removes CSV export, hides orderCode, and shows honest income summary',
        (tester) async {
      final repo = await _createTestRepo();
      repo.activeShopId = 'shop-1';
      final now = DateTime(2027, 1, 10, 14, 0);
      repo.orders
        ..clear()
        ..addAll([
          _makeOrder(
            id: 'cash-1',
            orderCode: 'PC-9301',
            shopId: 'shop-1',
            customerName: 'Sunita',
            status: OrderStatus.closed,
            placedAt: now,
            closedAt: now.add(const Duration(minutes: 20)),
            paymentMethod: PaymentMethod.cod,
            cashCollected: true,
            deliveryRating: 5,
          ),
          _makeOrder(
            id: 'cash-2',
            orderCode: 'PC-9302',
            shopId: 'shop-1',
            customerName: 'Tarun',
            status: OrderStatus.cancelled,
            placedAt: now,
          ),
        ]);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildPurchoonyTheme(),
          home: Scaffold(body: ShopCashHistoryScreen(repo: repo)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Shop Income Summary'), findsOneWidget);
      expect(find.text('COD Cash Collected'), findsOneWidget);
      expect(find.text('Khata Sales (Credit)'), findsOneWidget);
      expect(find.text('Pending COD Collection'), findsOneWidget);
      expect(find.text('Export Daily Cash Summary'), findsNothing);
      expect(find.textContaining('PC-'), findsNothing);
      expect(find.text('Sunita'), findsOneWidget);
      expect(find.text('Tarun'), findsOneWidget);
      expect(find.text('Cash Collected'), findsOneWidget);
    });
  });
}
