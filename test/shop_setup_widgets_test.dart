import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shop_manager/models/marketer_models.dart';
import 'package:shop_manager/models/supplier_models.dart';
import 'package:shop_manager/pages/marketers_page.dart';
import 'package:shop_manager/pages/suppliers_page.dart';
import 'package:shop_manager/providers/marketer_providers.dart';
import 'package:shop_manager/providers/supplier_providers.dart';
import 'package:shop_manager/services/marketer_repository.dart';
import 'package:shop_manager/services/supplier_repository.dart';
import 'package:shop_manager/widgets/shop_setup_checklist.dart';

class _EmptySupplierRepository implements SupplierRepository {
  @override
  Future<SupplierDashboardData> fetchDashboard() async =>
      const SupplierDashboardData(
        quickStats: <SupplierQuickStat>[],
        reorderSuggestions: <SupplierReorderSuggestion>[],
        trustedSuppliers: <SupplierTrustedItem>[],
        orders: <SupplierOrder>[],
        marketSuppliers: <SupplierMarketItem>[],
        activities: <SupplierActivityItem>[],
        categoryChips: <String>[],
        regionChips: <String>[],
        speedChips: <String>[],
        ratingChips: <String>[],
      );
}

class _EmptyMarketerRepository extends MockMarketerRepository {
  @override
  Future<MarketerOverviewData> fetchOverview() async =>
      const MarketerOverviewData(
        topPerformers: <MarketerSummary>[],
        allMarketers: <MarketerSummary>[],
        chatThreads: <MarketerChatThread>[],
        activeContracts: <ActiveMarketerContract>[],
        pastContracts: <PastMarketerContract>[],
      );
}

void main() {
  testWidgets('checklist shows only skipped setup items and routes correctly', (
    WidgetTester tester,
  ) async {
    String? opened;
    bool dismissed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShopSetupChecklist(
            payment: true,
            delivery: false,
            onPayment: () => opened = 'payment',
            onDelivery: () => opened = 'delivery',
            onDismiss: () => dismissed = true,
          ),
        ),
      ),
    );

    expect(find.text('Add payout method'), findsOneWidget);
    expect(find.text('Set delivery'), findsNothing);
    await tester.tap(find.text('Add payout method'));
    expect(opened, 'payment');
    await tester.tap(find.byTooltip('Dismiss checklist'));
    expect(dismissed, isTrue);
  });

  test('setup checklist completion removes its saved item', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'shop_setup_checklist_payment': true,
      'shop_setup_checklist_delivery': true,
    });

    await completeShopSetupChecklistItem('payment');

    final SharedPreferences preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool('shop_setup_checklist_payment'), isNull);
    expect(preferences.getBool('shop_setup_checklist_delivery'), isTrue);
  });

  test('setup intro seen state survives a fresh preference lookup', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    expect(await shopSetupIntroWasSeen(), isFalse);

    await markShopSetupIntroSeen();

    expect(await shopSetupIntroWasSeen(), isTrue);
  });

  testWidgets('suppliers page explains the empty state', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'import_tutorial_seen': true,
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          supplierRepositoryProvider.overrideWithValue(
            _EmptySupplierRepository(),
          ),
        ],
        child: const MaterialApp(home: SuppliersPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'No suppliers yet. Browse suppliers to import products and set your own price.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('marketers page explains the empty state', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          marketerRepositoryProvider.overrideWithValue(
            _EmptyMarketerRepository(),
          ),
        ],
        child: const MaterialApp(home: MarketersPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'No marketers yet. Marketers promote your shop and earn commission when their links generate sales.',
      ),
      findsOneWidget,
    );
  });
}
