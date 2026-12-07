import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shop_manager/models/shop.dart' show Shop, ShopThemeSettings;
import 'package:shop_manager/pages/onboarding/create_shop_page.dart';
import 'package:shop_manager/services/address_repository.dart';
import 'package:shop_manager/services/auth_service.dart';
import 'package:shop_manager/services/delivery_repository.dart';
import 'package:shop_manager/services/payment_repository.dart';
import 'package:shop_manager/services/shop_repository.dart';
import 'package:shop_manager/core/errors/app_exception.dart';

class _FakeShopRepository implements ShopRepository {
  bool exists = false;
  int createCalls = 0;

  @override
  Future<bool> hasShop() async => exists;

  @override
  Future<Shop> createShop(ShopCreateRequest request) async {
    createCalls++;
    exists = true;
    return Shop(
      id: 'shop-1',
      name: request.name,
      description: request.description,
      themeSettings: const ShopThemeSettings(),
    );
  }

  @override
  Future<Shop> fetchMyShop() async => Shop(
    id: 'shop-1',
    name: 'Shop',
    description: '',
    themeSettings: const ShopThemeSettings(),
  );

  @override
  Future<Shop> updateShop(ShopUpdateRequest request) => fetchMyShop();

  @override
  Future<void> updateThemeSettings(ThemeSettingsUpdateRequest request) async {}

  @override
  Future<List<ShopTheme>> fetchThemes() async => <ShopTheme>[];
}

class _FakeAddressRepository extends AddressRepository {
  _FakeAddressRepository({this.shipping = 'Existing account address'})
    : super(baseUrl: 'https://example.test');

  String? shipping;
  int saves = 0;
  bool failNext = false;

  @override
  Future<AddressPair> fetchMyAddresses() async =>
      AddressPair(shipping: shipping);

  @override
  Future<String> updateAddress({
    required String type,
    required String fullAddress,
  }) async {
    saves++;
    if (failNext) {
      failNext = false;
      throw const UnknownException(message: 'Address update failed. Retry.');
    }
    shipping = fullAddress;
    return fullAddress;
  }
}

class _FakePaymentRepository extends PaymentRepository {
  _FakePaymentRepository() : super(baseUrl: 'https://example.test');
  int telebirrSaves = 0;
  bool failNext = false;

  @override
  Future<void> updateTelebirr({required String phoneNumber}) async {
    telebirrSaves++;
    if (failNext) {
      failNext = false;
      throw const UnknownException(message: 'Payment save failed. Retry.');
    }
  }
}

class _FakeDeliveryRepository extends DeliveryRepository {
  _FakeDeliveryRepository() : super(baseUrl: 'https://example.test');
  int saves = 0;
  bool failNext = false;

  @override
  Future<DeliverySettings> updateDeliverySettings({
    required String regions,
    required double fee,
    required bool pickupAvailable,
    required String processingTimeLabel,
  }) async {
    saves++;
    if (failNext) {
      failNext = false;
      throw const UnknownException(message: 'Delivery save failed. Retry.');
    }
    return DeliverySettings(
      regions: regions,
      fee: fee,
      pickupAvailable: pickupAvailable,
      processingTime: processingTimeLabel,
    );
  }
}

Widget _setupPage({
  required _FakeShopRepository shop,
  required _FakeAddressRepository address,
  _FakePaymentRepository? payment,
  _FakeDeliveryRepository? delivery,
}) {
  return MaterialApp(
    home: CreateShopPage(
      shopRepository: shop,
      addressRepository: address,
      paymentRepository: payment ?? _FakePaymentRepository(),
      deliveryRepository: delivery ?? _FakeDeliveryRepository(),
    ),
  );
}

class _ShopCreateClient extends http.BaseClient {
  http.Request? request;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest value) async {
    request = value as http.Request;
    return http.StreamedResponse(
      Stream<List<int>>.value(
        utf8.encode(
          '{"id":"shop-1","name":"Bami Store","description":"Local goods"}',
        ),
      ),
      201,
    );
  }
}

class _AddressUpdateClient extends http.BaseClient {
  http.Request? request;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest value) async {
    request = value as http.Request;
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode('{"full_address":"Shop street"}')),
      200,
    );
  }
}

void main() {
  const MethodChannel secureStorageChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          secureStorageChannel,
          (MethodCall methodCall) async => null,
        );
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  testWidgets('shop name is required before moving to shop creation', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(
      _setupPage(
        shop: _FakeShopRepository(),
        address: _FakeAddressRepository(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(
      find.text('Enter a shop name with at least 2 characters.'),
      findsOneWidget,
    );
  });

  testWidgets('shop setup fits a small screen with large text', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.view.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.platformDispatcher.clearTextScaleFactorTestValue();
    });

    await tester.pumpWidget(
      _setupPage(
        shop: _FakeShopRepository(),
        address: _FakeAddressRepository(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Step 1 of 6'), findsOneWidget);
  });

  testWidgets('skipping payout and delivery preserves the shop and setup flags', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final _FakeShopRepository shop = _FakeShopRepository();
    final _FakeAddressRepository address = _FakeAddressRepository();
    await tester.pumpWidget(_setupPage(shop: shop, address: address));
    await tester.pumpAndSettle();

    expect(find.text('Step 1 of 6'), findsOneWidget);
    expect(
      find.text(
        'Could not load your saved setup. Check your connection and retry.',
      ),
      findsNothing,
    );
    expect(
      tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Continue'),
      ).onPressed,
      isNotNull,
    );
    await tester.enterText(find.byType(TextFormField).first, 'Bami Shop');
    expect(
      tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .first
          .controller
          ?.text,
      'Bami Shop',
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(shop.createCalls, 1);
    expect(find.text('Your default shipping address'), findsOneWidget);
    expect(
      tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .any((TextFormField field) =>
              field.controller?.text == 'Existing account address'),
      isTrue,
    );

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('How should you get paid?'), findsOneWidget);
    await tester.tap(find.text('Set up later').first);
    await tester.pumpAndSettle();
    expect(find.text('How will orders reach buyers?'), findsOneWidget);
    await tester.tap(find.text('Set up later').first);
    await tester.pumpAndSettle();
    expect(find.text('Review and finish'), findsOneWidget);
    await tester.tap(find.text('Create shop'));
    await tester.pumpAndSettle();

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('shop_setup_checklist_payment'), isTrue);
    expect(prefs.getBool('shop_setup_checklist_delivery'), isTrue);
    expect(shop.createCalls, 1);
    expect(find.text('Suppliers'), findsOneWidget);
  });

  testWidgets('intro dismissal is remembered when setup resumes after restart', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'shop_create_form_draft_v1': jsonEncode(<String, Object>{
        'step': 5,
        'shop_created': true,
      }),
    });
    final _FakeShopRepository shop = _FakeShopRepository()..exists = true;
    final _FakeAddressRepository address = _FakeAddressRepository(shipping: '');

    await tester.pumpWidget(_setupPage(shop: shop, address: address));
    await tester.pumpAndSettle();
    expect(find.text('Suppliers'), findsOneWidget);
    expect(find.text('Marketers'), findsOneWidget);

    await tester.tap(find.text('Maybe later'));
    await tester.pumpAndSettle();

    final SharedPreferences preferences = await SharedPreferences.getInstance();
    expect(
      preferences.getBool('shop_setup_suppliers_marketers_seen'),
      isTrue,
    );

    await preferences.setString(
      'shop_create_form_draft_v1',
      jsonEncode(<String, Object>{'step': 5, 'shop_created': true}),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_setupPage(shop: shop, address: address));
    await tester.pumpAndSettle();

    expect(find.text('Suppliers'), findsNothing);
    expect(find.text('Marketers'), findsNothing);
    expect(
      preferences.getBool('shop_setup_suppliers_marketers_seen'),
      isTrue,
    );
  });

  testWidgets('a failed address save retries that step without recreating shop', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final _FakeShopRepository shop = _FakeShopRepository();
    final _FakeAddressRepository address = _FakeAddressRepository(
      shipping: '',
    )..failNext = true;
    await tester.pumpWidget(_setupPage(shop: shop, address: address));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Bami Shop');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'Pickup street');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Address update failed. Retry.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(shop.createCalls, 1);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(shop.createCalls, 1);
    expect(address.saves, 2);
    expect(find.text('How should you get paid?'), findsOneWidget);
  });

  testWidgets('a failed payment save retries only payment', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final _FakeShopRepository shop = _FakeShopRepository();
    final _FakeAddressRepository address = _FakeAddressRepository(shipping: '');
    final _FakePaymentRepository payment = _FakePaymentRepository()
      ..failNext = true;
    await tester.pumpWidget(
      _setupPage(shop: shop, address: address, payment: payment),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Bami Shop');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'Home street');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '0912345678');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Payment save failed. Retry.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(shop.createCalls, 1);
    expect(address.saves, 1);
    expect(payment.telebirrSaves, 2);
    expect(find.text('How will orders reach buyers?'), findsOneWidget);
  });

  testWidgets('a failed delivery save retries only delivery', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final _FakeShopRepository shop = _FakeShopRepository();
    final _FakeAddressRepository address = _FakeAddressRepository(shipping: '');
    final _FakePaymentRepository payment = _FakePaymentRepository();
    final _FakeDeliveryRepository delivery = _FakeDeliveryRepository()
      ..failNext = true;
    await tester.pumpWidget(
      _setupPage(
        shop: shop,
        address: address,
        payment: payment,
        delivery: delivery,
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Bami Shop');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'Home street');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '0912345678');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Addis Ababa');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Delivery save failed. Retry.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(shop.createCalls, 1);
    expect(address.saves, 1);
    expect(payment.telebirrSaves, 1);
    expect(delivery.saves, 2);
    expect(find.text('Review and finish'), findsOneWidget);
  });

  testWidgets('setup resumes at the first unfinished step without recreating shop', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final _FakeShopRepository shop = _FakeShopRepository();
    final _FakeAddressRepository address = _FakeAddressRepository(
      shipping: '',
    );
    await tester.pumpWidget(_setupPage(shop: shop, address: address));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Bami Shop');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'Home street');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(shop.createCalls, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_setupPage(shop: shop, address: address));
    await tester.pumpAndSettle();

    expect(find.text('How should you get paid?'), findsOneWidget);
    expect(shop.createCalls, 1);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .any((TextFormField field) =>
              field.controller?.text == 'Home street'),
      isTrue,
    );
  });

  testWidgets('bank account number is never written to the setup draft', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final _FakeShopRepository shop = _FakeShopRepository();
    final _FakeAddressRepository address = _FakeAddressRepository(shipping: '');
    await tester.pumpWidget(_setupPage(shop: shop, address: address));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Bami Shop');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'Home street');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bank account').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).last,
      '1234567890123456',
    );
    await tester.pump(const Duration(milliseconds: 400));

    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final String? draft = preferences.getString('shop_create_form_draft_v1');
    expect(draft, isNot(contains('1234567890123456')));
    expect(draft, isNot(contains('password')));
    expect(draft, isNot(contains('token')));
  });

  test('shop name validation trims whitespace and enforces minimum length', () {
    expect(validateShopName(null), isNotNull);
    expect(validateShopName('  '), isNotNull);
    expect(validateShopName(' A '), isNotNull);
    expect(validateShopName(' Bami '), isNull);
  });

  test(
    'creating a shop sends current fields and returns persisted shop data',
    () async {
      final _ShopCreateClient client = _ShopCreateClient();
      await AuthSessionStore.save(
        const AuthSession(
          token: 'test-token',
          user: AuthUser(
            id: 'user-1',
            email: 'seller@example.com',
            name: 'Seller',
            shopName: '',
            role: 'SHOP_OWNER',
            phone: null,
          ),
        ),
      );
      addTearDown(() async => AuthSessionStore.clear());

      final Shop shop =
          await BackendShopRepository(
            baseUrl: 'https://example.test',
            client: client,
          ).createShop(
            const ShopCreateRequest(
              name: 'Bami Store',
              description: 'Local goods',
              domain: 'bami.example',
            ),
          );

      expect(client.request?.url.path, '/shops/');
      expect(jsonDecode(client.request!.body), <String, dynamic>{
        'name': 'Bami Store',
        'description': 'Local goods',
        'domain': 'bami.example',
      });
      expect(shop.id, 'shop-1');
      expect(shop.name, 'Bami Store');
    },
  );

  test('shop creation request preserves supported optional fields', () {
    expect(
      const ShopCreateRequest(name: 'Bami', description: '').toJson(),
      <String, dynamic>{'name': 'Bami', 'description': ''},
    );
  });

  test('setup address write targets the account shipping address endpoint', () async {
    final _AddressUpdateClient client = _AddressUpdateClient();
    await AddressRepository(
      baseUrl: 'https://example.test',
      client: client,
    ).updateAddress(type: 'shipping', fullAddress: 'Shop street');

    expect(client.request?.method, 'PUT');
    expect(client.request?.url.path, '/auth/addresses/shipping/');
    expect(jsonDecode(client.request!.body), <String, String>{
      'full_address': 'Shop street',
    });
  });
}
