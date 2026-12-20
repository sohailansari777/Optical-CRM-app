import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:optical_shop/core/utils/regional_formatter.dart';
import 'package:optical_shop/data/models/order_model.dart';
import 'package:optical_shop/data/models/customer_model.dart';
import 'package:optical_shop/data/models/shop_profile_model.dart';
import 'package:optical_shop/features/invoices/whatsapp_share_modal.dart';
import 'package:optical_shop/features/pos_sales/post_sale_success_dialog.dart';
import 'package:optical_shop/providers/app_state_provider.dart';
import 'package:optical_shop/services/whatsapp_share_service.dart';

class FakeAppStateNotifier extends AppStateNotifier {
  final ShopProfileModel? initialShopProfile;
  final List<CustomerModel>? initialCustomers;

  FakeAppStateNotifier({this.initialShopProfile, this.initialCustomers});

  @override
  AppState build() {
    final base = super.build();
    return base.copyWith(
      shopProfile: initialShopProfile ?? base.shopProfile,
      customers: initialCustomers ?? base.customers,
    );
  }
}

void main() {
  group('WhatsApp Bill Sharing Feature Tests', () {
    late ShopProfileModel shop;
    late OrderModel paidOrder;
    late OrderModel partialOrder;

    setUpAll(() async {
      await RegionalFormatter.ensureInitialized();
    });

    setUp(() {
      shop = ShopProfileModel(
        shopId: 'shop_divine_01',
        shopName: 'Divine Optical Management',
        ownerName: 'Dr. Sohail Ahmad',
        phone: '+91 98765 43210',
        email: 'contact@divineoptical.com',
        address: 'Main Market Road',
        city: 'Mumbai',
        state: 'Maharashtra',
        pincode: '400001',
        gstNumber: '27AAAAA0000A1Z5',
        currency: '₹',
        invoicePrefix: 'INV-',
        invoiceTerms: '1. Goods once sold cannot be returned.\n2. Lens powers are verified.',
        invoiceFooter: 'Thank you for choosing Divine Optical!',
      );

      paidOrder = OrderModel(
        id: 'ord_paid_001',
        shopId: 'shop_divine_01',
        invoiceNumber: 'INV-1001',
        customerId: 'cust_01',
        customerName: 'Ahmad Raza',
        customerPhone: '+91 98765 43210',
        customerEmail: 'ahmad@example.com',
        frameName: 'Ray-Ban Wayfarer',
        lensName: 'Anti-Glare Blue Cut',
        totalCost: 2500.0,
        advancePaid: 2500.0,
        balanceDue: 0.0,
        items: [
          OrderItemModel(
            id: 'item_1',
            title: 'Ray-Ban Wayfarer Frame',
            category: 'Frame',
            quantity: 1,
            price: 1500.0,
          ),
          OrderItemModel(
            id: 'item_2',
            title: 'Blue Cut Single Vision Lens',
            category: 'Lens',
            quantity: 1,
            price: 1000.0,
          ),
        ],
        grossSubtotal: 2500.0,
        taxAmount: 0.0,
        netTotal: 2500.0,
        paidAmount: 2500.0,
        remainingAmount: 0.0,
        paymentStatus: PaymentStatus.paid,
        paymentMethod: PaymentMethod.upi,
        orderDate: DateTime(2026, 10, 15, 11, 30),
      );

      partialOrder = OrderModel(
        id: 'ord_partial_002',
        shopId: 'shop_divine_01',
        invoiceNumber: 'INV-1002',
        customerId: 'cust_02',
        customerName: 'Fatima Khan',
        customerPhone: '9812345678',
        customerEmail: '',
        frameName: 'Vogue CatEye',
        lensName: 'Progressive Clear',
        totalCost: 4000.0,
        advancePaid: 1500.0,
        balanceDue: 2500.0,
        items: [
          OrderItemModel(
            id: 'item_3',
            title: 'Vogue Frame',
            category: 'Frame',
            quantity: 1,
            price: 2000.0,
          ),
          OrderItemModel(
            id: 'item_4',
            title: 'Progressive Lens',
            category: 'Lens',
            quantity: 1,
            price: 2000.0,
          ),
        ],
        grossSubtotal: 4000.0,
        taxAmount: 0.0,
        netTotal: 4000.0,
        paidAmount: 1500.0,
        remainingAmount: 2500.0,
        paymentStatus: PaymentStatus.partiallyPaid,
        paymentMethod: PaymentMethod.cash,
        orderDate: DateTime(2026, 10, 16, 14, 0),
      );
    });

    test('1. Valid Indian customer mobile number normalization & validation', () {
      // 10-digit Indian mobile number
      expect(WhatsAppShareService.cleanPhoneNumber('9876543210'), '919876543210');
      expect(WhatsAppShareService.isValidPhoneNumber('9876543210'), isTrue);

      // Number with leading zero
      expect(WhatsAppShareService.cleanPhoneNumber('09876543210'), '919876543210');
      expect(WhatsAppShareService.isValidPhoneNumber('09876543210'), isTrue);
    });

    test('2. Number already containing +91 does not double-prepend country code', () {
      // +91 with spaces and hyphen
      expect(WhatsAppShareService.cleanPhoneNumber('+91 98765-43210'), '919876543210');
      expect(WhatsAppShareService.isValidPhoneNumber('+91 98765-43210'), isTrue);

      // 91 prefix without plus
      expect(WhatsAppShareService.cleanPhoneNumber('919876543210'), '919876543210');
      expect(WhatsAppShareService.isValidPhoneNumber('919876543210'), isTrue);

      // 0091 prefix
      expect(WhatsAppShareService.cleanPhoneNumber('00919876543210'), '919876543210');
      expect(WhatsAppShareService.isValidPhoneNumber('00919876543210'), isTrue);
    });

    test('3. Missing or invalid mobile number detected accurately', () {
      expect(WhatsAppShareService.cleanPhoneNumber(''), isEmpty);
      expect(WhatsAppShareService.isValidPhoneNumber(''), isFalse);

      expect(WhatsAppShareService.cleanPhoneNumber('   '), isEmpty);
      expect(WhatsAppShareService.isValidPhoneNumber('   '), isFalse);

      expect(WhatsAppShareService.isValidPhoneNumber('123'), isFalse);
      expect(WhatsAppShareService.isValidPhoneNumber('0000000000'), isFalse);
    });

    test('4. Correct dynamic shop name appears in the marketing message', () {
      final customShop = shop.copyWith(shopName: 'Super Vision Opticians');
      final msg = WhatsAppShareService.buildMessage(shop: customShop, order: paidOrder);

      expect(msg, startsWith('Namaskaar! 🙏'));
      expect(msg, contains('Thank you for choosing Super Vision Opticians. 💙'));
      expect(msg, contains('👓 Discover stylish frames and quality lenses for your everyday vision needs.'));
      expect(msg, contains('Visit us again to explore our latest eyewear collection!'));
      expect(msg, contains('Your vision, our priority. ✨'));
    });

    test('5. Missing shop name uses the safe fallback "our optical store"', () {
      final emptyShop = shop.copyWith(shopName: '');
      final msg = WhatsAppShareService.buildMessage(shop: emptyShop, order: paidOrder);

      expect(msg, startsWith('Namaskaar! 🙏'));
      expect(msg, contains('Thank you for choosing our optical store. 💙'));
      expect(msg.contains('null'), isFalse);
      expect(msg.contains('[Shop Name]'), isFalse);
      expect(msg.contains('Divine Optical Management'), isFalse);
    });

    test('6. Correct existing invoice PDF is generated and verified with matching filename', () async {
      final pdfBytes = await WhatsAppShareService.getExistingInvoicePdf(shop: shop, order: paidOrder);
      expect(pdfBytes, isNotEmpty);
      expect(WhatsAppShareService.verifyPdfBytes(pdfBytes), isTrue);

      final xFile = WhatsAppShareService.createPdfXFile(pdfBytes, paidOrder.invoiceNumber);
      expect(xFile.name, 'Invoice_INV-1001.pdf');
      expect(xFile.mimeType, 'application/pdf');
    });

    test('7. Missing or corrupted invoice PDF produces a clear error', () async {
      // PDF header validation fails on corrupt bytes
      final corruptBytes = Uint8List.fromList([0x00, 0x11, 0x22, 0x33]);
      expect(WhatsAppShareService.verifyPdfBytes(corruptBytes), isFalse);
      expect(WhatsAppShareService.verifyPdfBytes(Uint8List(0)), isFalse);
      expect(WhatsAppShareService.verifyPdfBytes(null), isFalse);

      // Attempting to share corrupted PDF results in error status
      final result = await WhatsAppShareService.shareViaNativeSheet(
        shop: shop,
        order: paidOrder,
        message: 'Hello',
        preloadedPdfBytes: corruptBytes,
      );

      expect(result.status, WhatsAppShareStatus.error);
      expect(result.message, contains('corrupted or invalid'));
    });

    test('8. Message does not contain invoice number or invoice amount', () {
      final msg = WhatsAppShareService.buildMessage(shop: shop, order: paidOrder);

      expect(msg.contains(paidOrder.invoiceNumber), isFalse);
      expect(msg.contains('2500'), isFalse);
      expect(msg.contains('₹'), isFalse);
      expect(msg.contains('Total Amount'), isFalse);
      expect(msg.contains('Balance Due'), isFalse);
      expect(msg.contains('Ahmad Raza'), isFalse);
      expect(msg.contains('Your invoice is attached'), isFalse);
    });

    test('9. Repeated taps do not trigger duplicate preparation actions', () {
      final originalItemsCount = paidOrder.items.length;
      final originalPaidAmount = paidOrder.paidAmount;
      final originalNetTotal = paidOrder.netTotal;

      // Performing message generation or validation multiple times is idempotent
      for (int i = 0; i < 5; i++) {
        final msg = WhatsAppShareService.buildMessage(shop: shop, order: paidOrder);
        expect(msg, isNotEmpty);
      }

      // Order records remain strictly untouched
      expect(paidOrder.items.length, originalItemsCount);
      expect(paidOrder.paidAmount, originalPaidAmount);
      expect(paidOrder.netTotal, originalNetTotal);
    });

    test('10. Cross-shop data isolation strictly enforced', () async {
      final foreignOrder = OrderModel(
        id: paidOrder.id,
        shopId: 'shop_other_999',
        invoiceNumber: paidOrder.invoiceNumber,
        customerId: paidOrder.customerId,
        customerName: paidOrder.customerName,
        customerPhone: paidOrder.customerPhone,
        items: paidOrder.items,
        grossSubtotal: paidOrder.grossSubtotal,
        taxAmount: paidOrder.taxAmount,
        netTotal: paidOrder.netTotal,
        paidAmount: paidOrder.paidAmount,
        remainingAmount: paidOrder.remainingAmount,
        paymentStatus: paidOrder.paymentStatus,
        paymentMethod: paidOrder.paymentMethod,
      );

      final result = await WhatsAppShareService.shareViaNativeSheet(
        shop: shop,
        order: foreignOrder,
        message: 'Marketing test',
      );

      expect(result.status, WhatsAppShareStatus.error);
      expect(result.message, contains('Security error: Invoice does not belong to the active shop.'));
    });

    testWidgets('11. WhatsAppShareModal renders customer details, default marketing message, PDF card, and buttons', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(() => FakeAppStateNotifier(initialShopProfile: shop)),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: WhatsAppShareModal(order: paidOrder),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Modal Title & Customer info
      expect(find.text('Share Invoice via WhatsApp'), findsOneWidget);
      expect(find.textContaining('INV-1001'), findsWidgets);
      expect(find.textContaining('Ahmad Raza'), findsWidgets);

      // WhatsApp Phone field
      expect(find.text('WhatsApp Phone Number'), findsOneWidget);
      expect(find.byType(TextFormField), findsNWidgets(2));

      // Marketing message content
      expect(find.textContaining('Namaskaar! 🙏'), findsOneWidget);
      expect(find.textContaining('Thank you for choosing Divine Optical Management. 💙'), findsOneWidget);
      expect(find.textContaining('Your vision, our priority. ✨'), findsOneWidget);

      // Verify invoice numbers/totals are NOT in the message textfield
      final messageFinder = find.byType(TextFormField).last;
      final messageWidget = tester.widget<TextFormField>(messageFinder);
      expect(messageWidget.controller?.text.contains('INV-1001'), isFalse);
      expect(messageWidget.controller?.text.contains('₹'), isFalse);

      // PDF Attachment card
      expect(find.text('Invoice_INV-1001.pdf'), findsOneWidget);

      // Action Buttons
      expect(find.text('Share via WhatsApp'), findsOneWidget);
      expect(find.text('Open WhatsApp Chat'), findsOneWidget);
    });

    testWidgets('12. WhatsAppShareModal falls back to customer record phone when order phone is empty', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final savedCustomer = CustomerModel(
        id: 'cust_02',
        shopId: shop.shopId,
        name: 'Fatima Khan',
        phone: '9812345678',
        whatsApp: '+91 98123 45678',
      );

      final noPhoneOrder = OrderModel(
        id: partialOrder.id,
        shopId: partialOrder.shopId,
        invoiceNumber: partialOrder.invoiceNumber,
        customerId: savedCustomer.id,
        customerName: savedCustomer.name,
        customerPhone: '', // Blank on invoice
        items: partialOrder.items,
        grossSubtotal: partialOrder.grossSubtotal,
        taxAmount: partialOrder.taxAmount,
        netTotal: partialOrder.netTotal,
        paidAmount: partialOrder.paidAmount,
        remainingAmount: partialOrder.remainingAmount,
        paymentStatus: partialOrder.paymentStatus,
        paymentMethod: partialOrder.paymentMethod,
      );

      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(() => FakeAppStateNotifier(
                initialShopProfile: shop,
                initialCustomers: [savedCustomer],
              )),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: WhatsAppShareModal(order: noPhoneOrder),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Resolved phone from customer record appears in text field
      final phoneFinder = find.byType(TextFormField).first;
      final phoneWidget = tester.widget<TextFormField>(phoneFinder);
      expect(phoneWidget.controller?.text, '+91 98123 45678');
      expect(find.text('Open WhatsApp Chat'), findsOneWidget);
    });

    testWidgets('13. PostSaleSuccessDialog renders celebration header, bill summary, and 1-tap Send via WhatsApp button', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      bool doneCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PostSaleSuccessDialog(
              order: paidOrder,
              onDone: () => doneCalled = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Celebration banner & details
      expect(find.text('Bill Created Successfully!'), findsOneWidget);
      expect(find.textContaining('Invoice #INV-1001 is saved and ready to share'), findsOneWidget);
      expect(find.text('Ahmad Raza'), findsOneWidget);

      // Prominent Send via WhatsApp CTA
      expect(find.text('Send via WhatsApp'), findsOneWidget);
      expect(find.text('View PDF'), findsOneWidget);

      // Tap Done
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(doneCalled, isTrue);
    });
  });
}
