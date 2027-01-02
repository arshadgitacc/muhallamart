import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchoony/screens/customer_home_screen.dart';
import 'package:purchoony/services/purchoony_repository.dart';

void main() {
  late PurchoonyRepository repo;

  setUp(() {
    repo = PurchoonyRepository();
  });

  Widget buildTestApp(Widget child) {
    return MaterialApp(
      home: child,
    );
  }

  testWidgets('CustomerHomeScreen shows cart and customer home sections',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      buildTestApp(
        CustomerHomeScreen(repo: repo),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('DELIVERING TO'), findsOneWidget);
    expect(find.text('Shops Near You'), findsOneWidget);
    expect(find.text('Shop By Category'), findsOneWidget);
    expect(find.byTooltip('My Carts'), findsOneWidget);
    await tester.tap(find.byTooltip('My Carts'));
    await tester.pumpAndSettle();
    expect(find.text('My Carts'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('Popular Products'), findsOneWidget);
  });
}
