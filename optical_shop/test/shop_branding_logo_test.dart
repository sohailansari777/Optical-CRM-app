import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:optical_shop/core/widgets/shop_logo_view.dart';
import 'package:optical_shop/data/models/shop_profile_model.dart';
import 'package:optical_shop/data/models/order_model.dart';
import 'package:optical_shop/data/models/user_model.dart';
import 'package:optical_shop/providers/app_state_provider.dart';
import 'package:optical_shop/services/pdf_service.dart';
import 'package:optical_shop/features/settings/settings_screen.dart';

class FakeAppStateNotifier extends AppStateNotifier {
  final ShopProfileModel? initialShopProfile;
  final UserModel? initialUser;

  FakeAppStateNotifier({this.initialShopProfile, this.initialUser});

  @override
  AppState build() {
    final base = super.build();
    return base.copyWith(
      shopProfile: initialShopProfile ?? base.shopProfile,
      currentUser: initialUser ?? base.currentUser,
    );
  }
}

void main() {
  const sample1x1PngBase64 =
      'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

  group('Shop Branding & Logo Management Unit and Widget Tests', () {
    testWidgets('1. ShopLogoView displays fallback optical initials badge when logoUrl is empty',
        (tester) async {
      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(() => FakeAppStateNotifier(
                initialShopProfile: ShopProfileModel(
                  shopId: 'shop_1',
                  shopName: 'Bright Vision Optics',
                  ownerName: 'Sohail Khan',
                  phone: '+91 9876543210',
                  logoUrl: '',
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: ShopLogoView(width: 60, height: 40),
            ),
          ),
        ),
      );

      // Verify initials "BV" are rendered
      expect(find.text('BV'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('2. ShopLogoView renders Image.memory for data URI base64 logo with contain fit',
        (tester) async {
      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(() => FakeAppStateNotifier(
                initialShopProfile: ShopProfileModel(
                  shopId: 'shop_1',
                  shopName: 'Bright Vision Optics',
                  ownerName: 'Sohail Khan',
                  phone: '+91 9876543210',
                  logoUrl: sample1x1PngBase64,
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: ShopLogoView(width: 90, height: 60),
            ),
          ),
        ),
      );

      expect(find.byType(Image), findsOneWidget);
      final imageWidget = tester.widget<Image>(find.byType(Image));
      expect(imageWidget.fit, equals(BoxFit.contain));
    });

    testWidgets('3. Centralized update: modifying appStateProvider logoUrl updates all views reactively',
        (tester) async {
      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(() => FakeAppStateNotifier(
                initialShopProfile: ShopProfileModel(
                  shopId: 'shop_1',
                  shopName: 'Bright Vision Optics',
                  ownerName: 'Sohail Khan',
                  phone: '+91 9876543210',
                  logoUrl: '',
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  ShopLogoView(width: 60, height: 40),
                ],
              ),
            ),
          ),
        ),
      );

      // Initially fallback
      expect(find.text('BV'), findsOneWidget);
      expect(find.byType(Image), findsNothing);

      // Now simulate logo upload through state update
      final currentShop = container.read(appStateProvider).shopProfile;
      container
          .read(appStateProvider.notifier)
          .updateShopProfile(currentShop.copyWith(logoUrl: sample1x1PngBase64));

      await tester.pump();

      // Immediately reflects Image widget without reloading the screen
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('BV'), findsNothing);
    });

    testWidgets('4. SettingsScreen renders Section 1 Shop Branding with recommended settings and controls',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(() => FakeAppStateNotifier(
                initialShopProfile: ShopProfileModel(
                  shopId: 'shop_1',
                  shopName: 'Bright Vision Optics',
                  ownerName: 'Sohail Khan',
                  phone: '+91 9876543210',
                  logoUrl: '',
                ),
                initialUser: UserModel(
                  id: 'u1',
                  shopId: 'shop_1',
                  name: 'Sohail Khan',
                  email: 'sohail@vision.com',
                  phone: '+91 9876543210',
                  role: UserRole.owner,
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: SettingsScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Section Header
      expect(find.text('1. SHOP BRANDING & LOGO CONFIGURATION'), findsOneWidget);

      // Verify Recommended upload requirements are displayed beside upload control
      expect(find.text('RECOMMENDED UPLOAD SETTINGS'), findsOneWidget);
      expect(find.text('• Recommended aspect ratio: 3:2 landscape'), findsOneWidget);
      expect(find.text('• Recommended image size: 300 × 200 px'), findsOneWidget);
      expect(find.text('• Maximum file size: 1 MB'), findsOneWidget);
      expect(find.text('• Supported formats: PNG, JPG/JPEG, WebP'), findsOneWidget);
      expect(find.text('• Transparency: Preserved for PNG & WebP'), findsOneWidget);
      expect(find.text('• Fit: Contain-style fit (no stretching or cropping)'), findsOneWidget);

      // Verify Upload action button is present
      expect(find.text('Upload Shop Logo'), findsOneWidget);
      expect(find.text('No Logo Uploaded'), findsOneWidget);
    });

    testWidgets('5. SettingsScreen shows Replace and Remove buttons when logo is configured',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(() => FakeAppStateNotifier(
                initialShopProfile: ShopProfileModel(
                  shopId: 'shop_1',
                  shopName: 'Bright Vision Optics',
                  ownerName: 'Sohail Khan',
                  phone: '+91 9876543210',
                  logoUrl: sample1x1PngBase64,
                ),
                initialUser: UserModel(
                  id: 'u1',
                  shopId: 'shop_1',
                  name: 'Sohail Khan',
                  email: 'sohail@vision.com',
                  phone: '+91 9876543210',
                  role: UserRole.owner,
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: SettingsScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Active Logo Configured'), findsOneWidget);
      expect(find.text('Replace Logo'), findsOneWidget);
      expect(find.text('Remove Logo'), findsOneWidget);
    });

    test('6. Multi-shop isolation: Shop A and Shop B maintain completely isolated logos', () {
      final shopA = ShopProfileModel(
        shopId: 'shop_A',
        shopName: 'Shop A Optics',
        ownerName: 'Owner A',
        phone: '111',
        logoUrl: '/uploads/logos/logo-shop_A-123.png',
      );

      final shopB = ShopProfileModel(
        shopId: 'shop_B',
        shopName: 'Shop B Eyecare',
        ownerName: 'Owner B',
        phone: '222',
        logoUrl: '/uploads/logos/logo-shop_B-456.png',
      );

      expect(shopA.resolvedLogoUrl, contains('shop_A'));
      expect(shopB.resolvedLogoUrl, contains('shop_B'));
      expect(shopA.resolvedLogoUrl, isNot(equals(shopB.resolvedLogoUrl)));

      // Removing shop B logo does not affect shop A
      final clearedB = shopB.copyWith(logoUrl: '');
      expect(clearedB.hasCustomLogo, isFalse);
      expect(shopA.hasCustomLogo, isTrue);
    });

    test('7. PDF generation renders cleanly with configured shop logo without throwing', () async {
      final shop = ShopProfileModel(
        shopId: 'shop_1',
        shopName: 'Bright Vision Optics',
        ownerName: 'Sohail Khan',
        phone: '+91 9876543210',
        logoUrl: sample1x1PngBase64,
      );

      final order = OrderModel(
        id: 'ord_1',
        shopId: 'shop_1',
        invoiceNumber: 'INV-1001',
        customerId: 'cust_1',
        customerName: 'Aarav Sharma',
        customerPhone: '9876543210',
        orderDate: DateTime(2026, 10, 16, 14, 30),
        status: OrderStatus.confirmed,
        paymentStatus: PaymentStatus.paid,
        paymentMethod: PaymentMethod.cash,
        deliveryStatus: DeliveryStatus.delivered,
        items: const [],
        grossSubtotal: 3500.0,
        taxAmount: 0.0,
        netTotal: 3500.0,
        paidAmount: 3500.0,
        remainingAmount: 0.0,
      );

      final pdfBytes = await PdfService.generateInvoicePdf(shop: shop, order: order);
      expect(pdfBytes, isNotNull);
      expect(pdfBytes.length, greaterThan(1000));
    });

    testWidgets('8. SettingsScreen displays clearly visible Settings -> Shop Branding breadcrumb tag',
        (tester) async {
      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(() => FakeAppStateNotifier(
                initialShopProfile: ShopProfileModel(
                  shopId: 'shop_1',
                  shopName: 'Bright Vision Optics',
                  ownerName: 'Sohail Khan',
                  phone: '+91 9876543210',
                ),
                initialUser: UserModel(
                  id: 'u1',
                  shopId: 'shop_1',
                  name: 'Sohail Khan',
                  email: 'sohail@vision.com',
                  phone: '+91 9876543210',
                  role: UserRole.owner,
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: SettingsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Settings → Shop Branding'), findsOneWidget);
    });

    testWidgets('9. Staff role cannot modify branding and sees authorization note',
        (tester) async {
      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(() => FakeAppStateNotifier(
                initialShopProfile: ShopProfileModel(
                  shopId: 'shop_1',
                  shopName: 'Bright Vision Optics',
                  ownerName: 'Sohail Khan',
                  phone: '+91 9876543210',
                  logoUrl: sample1x1PngBase64,
                ),
                initialUser: UserModel(
                  id: 'u2',
                  shopId: 'shop_1',
                  name: 'Staff Member',
                  email: 'staff@vision.com',
                  phone: '+91 9876543210',
                  role: UserRole.staff,
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: SettingsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Note: Only authorized Shop Owners can upload, replace, or remove the shop logo.'),
        findsOneWidget,
      );

      // Verify buttons are disabled (onPressed is null)
      final replaceBtn = tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Replace Logo'));
      expect(replaceBtn.onPressed, isNull);

      final removeBtn = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Remove Logo'));
      expect(removeBtn.onPressed, isNull);
    });

    testWidgets('10. ShopLogoView cleanly renders neutral initials badge without broken image',
        (tester) async {
      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(() => FakeAppStateNotifier(
                initialShopProfile: ShopProfileModel(
                  shopId: 'shop_1',
                  shopName: 'Opti Vision',
                  ownerName: 'Owner',
                  phone: '1234567890',
                  logoUrl: '',
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: ShopLogoView(
                shopName: 'Opti Vision',
                width: 80,
                height: 50,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Renders initials "OV" cleanly without broken-image icon
      expect(find.text('OV'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
  });
}
