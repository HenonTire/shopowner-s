import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop_manager/navigation/seller_navigation.dart';
import 'package:shop_manager/pages/main_navigation_page.dart';
import 'package:shop_manager/pages/onboarding/create_shop_page.dart';
import 'package:shop_manager/pages/onboarding/shop_access_gate.dart';

void main() {
  testWidgets('seller home destination is the main seller navigation page',
      (WidgetTester tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (BuildContext value) {
        context = value;
        return const SizedBox.shrink();
      }),
    ));

    expect(sellerHomePageBuilder(context), isA<MainNavigationPage>());
  });

  testWidgets('replacing with seller home clears onboarding from the stack',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (BuildContext context) {
        return Scaffold(
          body: Column(
            children: <Widget>[
              const Text('Onboarding'),
              TextButton(
                onPressed: () => replaceWithSellerHome(
                  context,
                  pageBuilder: (_) => const Scaffold(
                    body: Center(child: Text('Seller Home')),
                  ),
                ),
                child: const Text('Finish'),
              ),
            ],
          ),
        );
      }),
    ));

    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();

    expect(find.text('Seller Home'), findsOneWidget);
    expect(find.text('Onboarding'), findsNothing);
  });

  testWidgets('an account without a shop is sent to shop setup',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: ShopAccessGate(hasShopChecker: () async => false),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(CreateShopPage), findsOneWidget);
    expect(find.byType(MainNavigationPage), findsNothing);
  });

  testWidgets('a returning seller with a shop skips onboarding',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: ShopAccessGate(
        hasShopChecker: () async => true,
        homePageBuilder: (_) => const Scaffold(
          body: Center(child: Text('Seller Dashboard')),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Seller Dashboard'), findsOneWidget);
    expect(find.byType(CreateShopPage), findsNothing);
  });
}
