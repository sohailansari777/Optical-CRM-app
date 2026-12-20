import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:optical_shop/core/utils/regional_formatter.dart';
import 'package:optical_shop/data/models/order_model.dart';
import 'package:optical_shop/data/models/prescription_model.dart';
import 'package:optical_shop/data/models/shop_profile_model.dart';
import 'package:optical_shop/features/invoices/invoices_screen.dart';
import 'package:optical_shop/features/invoices/pdf_invoice_modal.dart';
import 'package:optical_shop/features/invoices/whatsapp_share_modal.dart';
import 'package:optical_shop/providers/app_state_provider.dart';
import 'package:optical_shop/services/pdf_service.dart';
import 'package:optical_shop/services/whatsapp_share_service.dart';

class _TestAppStateNotifier extends AppStateNotifier {
  final ShopProfileModel testShop;
  final List<OrderModel>? testOrders;

  _TestAppStateNotifier(this.testShop, {this.testOrders});

  @override
  AppState build() {
    final base = super.build();
    return base.copyWith(
      shopProfile: testShop,
      orders: testOrders ?? base.orders,
    );
  }
}

/// Extracts all rendered text tokens from an uncompressed PDF stream (`compress: false`).
String _extractPdfText(List<int> bytes) {
  final raw = latin1.decode(bytes, allowInvalid: true);
  final matches = RegExp(r'\[\(((?:\\.|[^\\)])*)\)\]TJ').allMatches(raw);
  return matches
      .map((m) => (m.group(1) ?? '').replaceAll(r'\(', '(').replaceAll(r'\)', ')'))
      .join(' ');
}

void main() {
  group('Invoice Design 1 (Detailed) & Design 2 (Without Lens Power) Tests', () {
    late ShopProfileModel shop;
    late OrderModel referenceOrder;

    setUpAll(() async {
      await RegionalFormatter.ensureInitialized();
    });

    setUp(() {
      PdfService.clearAllCache();

      shop = ShopProfileModel(
        shopId: 'shop_ref_01',
        shopName: 'EYE CON',
        ownerName: 'Sohail',
        phone: '9876543210',
        email: 'shop@example.com',
        address: 'Address Line 1',
        city: 'City',
        pincode: '000000',
        defaultGstRate: 18.0,
        invoiceTerms:
            '1. Goods once sold will not be taken back.\n2. Please collect your prescription before leaving.',
      );

      referenceOrder = OrderModel(
        id: 'ord_ref_007',
        shopId: shop.shopId,
        invoiceNumber: 'INV-2026-0007',
        customerId: 'cust_sohail',
        customerName: 'Sohail',
        customerPhone: '9852674204',
        customerAddress: '',
        orderDate: DateTime(2026, 10, 16),
        prescription: PrescriptionModel(
          id: 'rx_007',
          customerId: 'cust_sohail',
          rightEye: EyeMetrics(
            sph: '-3.00',
            cyl: '-0.50',
            axis: '90',
            add: '+1.50',
            pd: '32',
          ),
          leftEye: EyeMetrics(
            sph: '-2.25',
            cyl: '-0.25',
            axis: '85',
            add: '+1.50',
            pd: '31',
          ),
        ),
        items: [
          OrderItemModel(
            id: 'item_1',
            title: 'Eye con',
            category: 'Frame',
            price: 1500.0,
            quantity: 1,
          ),
          OrderItemModel(
            id: 'item_2',
            title: 'PG B.B',
            category: 'Lens',
            price: 500.0,
            quantity: 1,
          ),
        ],
        grossSubtotal: 2000.0,
        discount: 0.0,
        taxAmount: 0.0,
        netTotal: 2000.0,
        paidAmount: 2000.0,
        remainingAmount: 0.0,
        paymentStatus: PaymentStatus.paid,
        paymentMethod: PaymentMethod.cash,
      );
    });

    test('Invoice 1 (Detailed) renders full prescription table and billing details', () async {
      final bytes = await PdfService.generateInvoicePdf(
        shop: shop,
        order: referenceOrder,
        template: InvoiceTemplate.detailed,
        compress: false,
      );

      expect(WhatsAppShareService.verifyPdfBytes(bytes), isTrue);
      final pdfText = _extractPdfText(bytes);

      // Header, customer, payment, items, totals, footer
      expect(pdfText, contains('EYE CON'));
      expect(pdfText, contains('INV-2026-0007'));
      expect(pdfText, contains('CUSTOMER DETAILS'));
      expect(pdfText, contains('Sohail'));
      expect(pdfText, contains('9852674204'));
      expect(pdfText, contains('PAYMENT METHOD'));
      expect(pdfText, contains('PURCHASED ITEMS'));
      expect(pdfText, contains('Eye con'));
      expect(pdfText, contains('PG B.B'));
      expect(pdfText, contains('TOTAL AMOUNT:'));
      expect(pdfText, contains('Amount Paid:'));
      expect(pdfText, contains('Authorized Signature'));

      // Full prescription details present in Invoice 1
      expect(pdfText, contains('OPTICAL PRESCRIPTION'));
      expect(pdfText, contains('Eye (OD/OS)'));
      expect(pdfText, contains('SPH'));
      expect(pdfText, contains('CYL'));
      expect(pdfText, contains('AXIS'));
      expect(pdfText, contains('ADD'));
      expect(pdfText, contains('PD'));
      expect(pdfText, contains('Right Eye (OD)'));
      expect(pdfText, contains('Left Eye (OS)'));
      expect(pdfText, contains('-3.00'));
      expect(pdfText, contains('-2.25'));
      expect(pdfText, contains('-0.50'));
      expect(pdfText, contains('-0.25'));
      expect(pdfText, contains('+1.50'));
      expect(pdfText, contains('32'));
      expect(pdfText, contains('31'));
    });

    test('Invoice 2 (Without Lens Power) removes all prescription info while keeping identical billing layout', () async {
      final detailedBytes = await PdfService.generateInvoicePdf(
        shop: shop,
        order: referenceOrder,
        template: InvoiceTemplate.detailed,
        compress: false,
      );
      final customerBytes = await PdfService.generateInvoicePdf(
        shop: shop,
        order: referenceOrder,
        template: InvoiceTemplate.customerWithoutPower,
        compress: false,
      );

      expect(WhatsAppShareService.verifyPdfBytes(customerBytes), isTrue);
      expect(customerBytes.length, lessThan(detailedBytes.length));

      final pdfText = _extractPdfText(customerBytes);

      // All normal invoice sections remain identical
      expect(pdfText, contains('EYE CON'));
      expect(pdfText, contains('INVOICE'));
      expect(pdfText, contains('INV-2026-0007'));
      expect(pdfText, contains('16 Oct 2026'));
      expect(pdfText, contains('PAID'));
      expect(pdfText, contains('CUSTOMER DETAILS'));
      expect(pdfText, contains('Sohail'));
      expect(pdfText, contains('9852674204'));
      expect(pdfText, contains('PAYMENT METHOD'));
      expect(pdfText, contains('Cash'));
      expect(pdfText, contains('PURCHASED ITEMS'));
      expect(pdfText, contains('Eye con'));
      expect(pdfText, contains('PG B.B'));
      expect(pdfText, contains('Subtotal:'));
      expect(pdfText, contains('Discount:'));
      expect(pdfText, contains('GST (18%):'));
      expect(pdfText, contains('TOTAL AMOUNT:'));
      expect(pdfText, contains('Amount Paid:'));
      expect(pdfText, contains('Terms & Conditions:'));
      expect(pdfText, contains('Authorized Signature'));

      // Zero prescription / lens-power details present
      expect(pdfText, isNot(contains('OPTICAL PRESCRIPTION')));
      expect(pdfText, isNot(contains('Right Eye')));
      expect(pdfText, isNot(contains('Left Eye')));
      expect(pdfText, isNot(contains('OD/OS')));
      expect(pdfText, isNot(contains('SPH')));
      expect(pdfText, isNot(contains('CYL')));
      expect(pdfText, isNot(contains('AXIS')));
      expect(pdfText, isNot(contains('ADD')));
      expect(pdfText, isNot(contains('-3.00')));
      expect(pdfText, isNot(contains('-2.25')));
      expect(pdfText, isNot(contains('-0.50')));
      expect(pdfText, isNot(contains('-0.25')));
      expect(pdfText, isNot(contains('+1.50')));
      expect(pdfText, isNot(contains(' 32 ')));
      expect(pdfText, isNot(contains(' 31 ')));

      // Original order prescription object in app state is never mutated or deleted
      expect(referenceOrder.prescription, isNotNull);
      expect(referenceOrder.prescription!.rightEye.sph, '-3.00');
    });

    test('Cache stores Detailed and Customer templates separately and invalidates both', () async {
      final bytes1 = await PdfService.getOrGenerateInvoicePdf(
        shop: shop,
        order: referenceOrder,
        template: InvoiceTemplate.detailed,
      );
      final bytes2 = await PdfService.getOrGenerateInvoicePdf(
        shop: shop,
        order: referenceOrder,
        template: InvoiceTemplate.customerWithoutPower,
      );

      expect(bytes1, isNot(equals(bytes2)));
      expect(
        PdfService.isPdfCached(
          shop: shop,
          order: referenceOrder,
          template: InvoiceTemplate.detailed,
        ),
        isTrue,
      );
      expect(
        PdfService.isPdfCached(
          shop: shop,
          order: referenceOrder,
          template: InvoiceTemplate.customerWithoutPower,
        ),
        isTrue,
      );

      PdfService.invalidateCache(shopId: shop.shopId, orderId: referenceOrder.id);

      expect(
        PdfService.isPdfCached(
          shop: shop,
          order: referenceOrder,
          template: InvoiceTemplate.detailed,
        ),
        isFalse,
      );
      expect(
        PdfService.isPdfCached(
          shop: shop,
          order: referenceOrder,
          template: InvoiceTemplate.customerWithoutPower,
        ),
        isFalse,
      );
    });

    test('Filename helper differentiates Detailed vs Customer template', () {
      expect(
        WhatsAppShareService.buildPdfFilename(
          'INV-2026-0007',
          template: InvoiceTemplate.detailed,
        ),
        'Invoice_INV-2026-0007.pdf',
      );
      expect(
        WhatsAppShareService.buildPdfFilename(
          'INV-2026-0007',
          template: InvoiceTemplate.customerWithoutPower,
        ),
        'Invoice_INV-2026-0007_Customer.pdf',
      );
    });

    testWidgets('PdfInvoiceModal and WhatsAppShareModal show both template options and switch cleanly', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStateProvider.overrideWith(() => _TestAppStateNotifier(shop)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: PdfInvoiceModal(order: referenceOrder),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Detailed Invoice – With Lens Power'), findsOneWidget);
      expect(find.text('Customer Invoice – Without Lens Power'), findsOneWidget);

      await tester.tap(find.text('Customer Invoice – Without Lens Power'));
      await tester.pump();

      // Now test WhatsAppShareModal template switching updates attached PDF filename
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStateProvider.overrideWith(() => _TestAppStateNotifier(shop)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: WhatsAppShareModal(order: referenceOrder),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Detailed Invoice – With Lens Power'), findsOneWidget);
      expect(find.text('Customer Invoice – Without Lens Power'), findsOneWidget);
      expect(find.text('Invoice_INV-2026-0007.pdf'), findsOneWidget);

      final customerOption = find.text('Customer Invoice – Without Lens Power');
      await tester.ensureVisible(customerOption);
      await tester.tap(customerOption);
      await tester.pumpAndSettle();

      expect(find.text('Invoice_INV-2026-0007_Customer.pdf'), findsOneWidget);
    });

    testWidgets('InvoicesScreen visibly displays both With Power and Without Power invoice options and Send menu', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStateProvider.overrideWith(
              () => _TestAppStateNotifier(shop, testOrders: [referenceOrder]),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: InvoicesScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Detailed Invoice – With Lens Power'), findsOneWidget);
      expect(find.text('Customer Invoice – Without Lens Power'), findsOneWidget);
      expect(find.text('With Power'), findsOneWidget);
      expect(find.text('Without Power'), findsOneWidget);
      expect(find.text('Send'), findsOneWidget);

      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();

      expect(find.text('Send With Lens Power'), findsOneWidget);
      expect(find.text('Send Without Lens Power'), findsOneWidget);
    });
  });
}
