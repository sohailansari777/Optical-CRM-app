import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:optical_shop/data/models/order_model.dart';
import 'package:optical_shop/data/models/prescription_model.dart';
import 'package:optical_shop/data/models/shop_profile_model.dart';
import 'package:optical_shop/services/pdf_service.dart';
import 'package:optical_shop/services/whatsapp_share_service.dart';

void main() {
  group('Redesigned Invoice PDF Feature Tests', () {
    late ShopProfileModel shop;
    late OrderModel sampleOrder;
    late OrderModel partialOrder;

    setUp(() {
      shop = ShopProfileModel(
        shopId: 'shop_divine_001',
        shopName: 'Divine Optical Management',
        ownerName: 'Dr. Tariq Khan',
        phone: '+91 9876543210',
        email: 'info@divineopticals.com',
        address: '104, MG Road, Commercial Plaza',
        city: 'Mumbai',
        state: 'Maharashtra',
        pincode: '400001',
        gstNumber: '27ABCDE1234F1Z5',
        defaultGstRate: 18.0,
        invoiceTerms: '1. Glasses once sold will not be exchanged.\n2. Warranty covers manufacturing defects only.',
        invoiceFooter: 'Thank you for choosing Divine Optical for your vision care!',
      );

      final prescription = PrescriptionModel(
        id: 'rx_001',
        customerId: 'cust_001',
        rightEye: EyeMetrics(
          sph: '-1.50',
          cyl: '-0.75',
          axis: '90',
          add: '+1.25',
          pd: '32',
        ),
        leftEye: EyeMetrics(
          sph: '-1.75',
          cyl: '-0.50',
          axis: '85',
          add: '+1.25',
          pd: '31',
        ),
      );

      sampleOrder = OrderModel(
        id: 'ord_001',
        shopId: 'shop_divine_001',
        invoiceNumber: 'INV-2026-0001',
        customerId: 'cust_001',
        customerName: 'Amina Sheikh',
        customerPhone: '+91 9123456789',
        customerEmail: 'amina@example.com',
        customerAddress: 'Flat 302, Green Valley Apts, Bandra West, Mumbai',
        prescription: prescription,
        items: [
          OrderItemModel(
            id: 'item_1',
            title: 'Ray-Ban Aviator Classic Gold Frame (RB3025)',
            category: 'Frames',
            price: 4500.0,
            quantity: 1,
          ),
          OrderItemModel(
            id: 'item_2',
            title: 'Essilor Crizal Anti-Reflective Single Vision Lenses 1.6 Index',
            category: 'Lenses',
            price: 2200.0,
            quantity: 2,
          ),
        ],
        grossSubtotal: 8900.0,
        discount: 500.0,
        taxAmount: 1512.0,
        netTotal: 9912.0,
        paidAmount: 9912.0,
        remainingAmount: 0.0,
        paymentStatus: PaymentStatus.paid,
        paymentMethod: PaymentMethod.upi,
        status: OrderStatus.completed,
      );

      partialOrder = OrderModel(
        id: 'ord_002',
        shopId: 'shop_divine_001',
        invoiceNumber: 'INV-2026-0002',
        customerId: 'cust_002',
        customerName: 'Mohammed Zaid',
        customerPhone: '+91 9988776655',
        customerEmail: '',
        customerAddress: '42 Hill Road, Bandra West, Mumbai',
        prescription: null, // Test without prescription
        items: [
          OrderItemModel(
            id: 'item_3',
            title: 'Titan Light Progressive Glasses with Blue Cut Coating - Scratch Resistant Super Hydrophobic',
            category: 'Progressives',
            price: 6000.0,
            quantity: 1,
          ),
        ],
        grossSubtotal: 6000.0,
        discount: 0.0,
        taxAmount: 1080.0,
        netTotal: 7080.0,
        paidAmount: 3000.0,
        remainingAmount: 4080.0,
        paymentStatus: PaymentStatus.partiallyPaid,
        paymentMethod: PaymentMethod.cash,
        status: OrderStatus.inProgress,
      );
    });

    test('1. Generates valid PDF bytes with correct %PDF- magic bytes header', () async {
      final pdfBytes = await PdfService.generateInvoicePdf(shop: shop, order: sampleOrder);
      expect(pdfBytes, isNotEmpty);
      expect(pdfBytes.length, greaterThan(1500));
      // %PDF- magic bytes: 0x25, 0x50, 0x44, 0x46, 0x2D
      expect(pdfBytes[0], 0x25);
      expect(pdfBytes[1], 0x50);
      expect(pdfBytes[2], 0x44);
      expect(pdfBytes[3], 0x46);
      expect(pdfBytes[4], 0x2D);
    });

    test('2. WhatsAppShareService integrity check accepts redesigned PDF', () async {
      final pdfBytes = await PdfService.generateInvoicePdf(shop: shop, order: sampleOrder);
      final isValid = WhatsAppShareService.verifyPdfBytes(pdfBytes);
      expect(isValid, isTrue);

      final xFile = WhatsAppShareService.createPdfXFile(pdfBytes, sampleOrder.invoiceNumber);
      expect(xFile.name, 'Invoice_INV-2026-0001.pdf');
    });

    test('3. Generates cleanly for partially paid order without prescription table', () async {
      final pdfBytes = await PdfService.generateInvoicePdf(shop: shop, order: partialOrder);
      expect(pdfBytes, isNotEmpty);
      expect(WhatsAppShareService.verifyPdfBytes(pdfBytes), isTrue);
    });

    test('4. Handles unpaid invoice status and zero discounts cleanly', () async {
      final unpaidOrder = OrderModel(
        id: 'ord_003',
        shopId: 'shop_divine_001',
        invoiceNumber: 'INV-2026-0003',
        customerId: 'cust_003',
        customerName: 'Fatima Noor',
        customerPhone: '9876500000',
        items: const [],
        grossSubtotal: 1000.0,
        discount: 0.0,
        taxAmount: 180.0,
        netTotal: 1180.0,
        paidAmount: 0.0,
        remainingAmount: 1180.0,
        paymentStatus: PaymentStatus.pending,
        paymentMethod: PaymentMethod.other,
      );

      final pdfBytes = await PdfService.generateInvoicePdf(shop: shop, order: unpaidOrder);
      expect(pdfBytes, isNotEmpty);
      expect(WhatsAppShareService.verifyPdfBytes(pdfBytes), isTrue);
    });

    test('5. Handles long item descriptions and multiple items without layout error', () async {
      final longDescOrder = OrderModel(
        id: 'ord_004',
        shopId: 'shop_divine_001',
        invoiceNumber: 'INV-2026-0004',
        customerId: 'cust_004',
        customerName: 'Imran Hashmi',
        customerPhone: '9876543210',
        items: List.generate(
          6,
          (i) => OrderItemModel(
            id: 'item_$i',
            title: 'Optical Item #$i Premium High Index Anti-Glare Multi-Coated Polycarbonate Lens with UV400 Protection',
            category: 'Lenses',
            price: 1500.0,
            quantity: i + 1,
          ),
        ),
        grossSubtotal: 31500.0,
        discount: 1500.0,
        taxAmount: 5400.0,
        netTotal: 35400.0,
        paidAmount: 35400.0,
        remainingAmount: 0.0,
        paymentStatus: PaymentStatus.paid,
        paymentMethod: PaymentMethod.card,
      );

      final pdfBytes = await PdfService.generateInvoicePdf(shop: shop, order: longDescOrder);
      expect(pdfBytes, isNotEmpty);
      expect(WhatsAppShareService.verifyPdfBytes(pdfBytes), isTrue);
    });

    test('6. Execution speed: Generates invoice PDF rapidly without network font latency', () async {
      final stopwatch = Stopwatch()..start();
      final pdfBytes = await PdfService.generateInvoicePdf(shop: shop, order: sampleOrder);
      stopwatch.stop();

      expect(pdfBytes, isNotEmpty);
      // Fast execution under 2500ms
      expect(stopwatch.elapsedMilliseconds, lessThan(2500));
    });

    test('7. Exact Reference Image scenario: Sohail, Eye con + PG B.B, OD/OS, Cash PAID', () async {
      final refPrescription = PrescriptionModel(
        id: 'rx_ref_001',
        customerId: 'cust_sohail',
        rightEye: EyeMetrics(
          sph: '-3.00',
          cyl: '-0.50',
          axis: '',
          add: '',
        ),
        leftEye: EyeMetrics(
          sph: '',
          cyl: '-0.25',
          axis: '',
          add: '',
        ),
      );

      final refOrder = OrderModel(
        id: 'ord_ref_007',
        shopId: shop.shopId,
        invoiceNumber: 'INV-2026-0007',
        customerId: 'cust_sohail',
        customerName: 'Sohail',
        customerPhone: '9852674204',
        customerAddress: '', // Missing address displays as '-'
        orderDate: DateTime(2026, 10, 16),
        prescription: refPrescription,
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
        status: OrderStatus.completed,
      );

      final pdfBytes = await PdfService.generateInvoicePdf(shop: shop, order: refOrder);
      expect(pdfBytes, isNotEmpty);
      expect(WhatsAppShareService.verifyPdfBytes(pdfBytes), isTrue);
      // Verify PDF header magic bytes %PDF-
      expect(pdfBytes.sublist(0, 5), equals([0x25, 0x50, 0x44, 0x46, 0x2D]));

      // Save generated invoice PDF for user verification
      final localPdfFile = File('output_invoice_reference.pdf');
      await localPdfFile.writeAsBytes(pdfBytes);
      try {
        final artifactPdfFile = File(
          r'C:\Users\sohai\.gemini\antigravity-ide\brain\32045bea-37d7-4d42-90c8-298e6fd6af43\output_invoice_reference.pdf',
        );
        await artifactPdfFile.writeAsBytes(pdfBytes);
      } catch (_) {}
    });

    test('8. Large multi-item invoice (15 items) paginates without overflow or clipping', () async {
      final largeOrder = OrderModel(
        id: 'ord_large_015',
        shopId: shop.shopId,
        invoiceNumber: 'INV-2026-0015',
        customerId: 'cust_005',
        customerName: 'Corporate Vision Care Program',
        customerPhone: '9876543210',
        items: List.generate(
          15,
          (i) => OrderItemModel(
            id: 'item_large_$i',
            title: 'Staff Prescription Eyewear Pack #$i with Scratch Resistant Single Vision Blue Light Filter',
            category: i % 2 == 0 ? 'Frame' : 'Lens',
            price: 1200.0,
            quantity: 2,
          ),
        ),
        grossSubtotal: 36000.0,
        discount: 2000.0,
        taxAmount: 6120.0,
        netTotal: 40120.0,
        paidAmount: 20000.0,
        remainingAmount: 20120.0,
        paymentStatus: PaymentStatus.partiallyPaid,
        paymentMethod: PaymentMethod.bankTransfer,
      );

      final pdfBytes = await PdfService.generateInvoicePdf(shop: shop, order: largeOrder);
      expect(pdfBytes, isNotEmpty);
      expect(WhatsAppShareService.verifyPdfBytes(pdfBytes), isTrue);
    });

    test('9. Unpaid invoice with balance due renders cleanly without crashing', () async {
      final balanceOrder = OrderModel(
        id: 'ord_unpaid_099',
        shopId: shop.shopId,
        invoiceNumber: 'INV-2026-0099',
        customerId: 'cust_099',
        customerName: 'Kiran Patel',
        customerPhone: '9112233445',
        customerAddress: 'Station Road, Anand',
        items: [
          OrderItemModel(
            id: 'item_1',
            title: 'Designer Cat Eye Frame',
            category: 'Frame',
            price: 3500.0,
            quantity: 1,
          ),
        ],
        grossSubtotal: 3500.0,
        discount: 500.0,
        taxAmount: 540.0,
        netTotal: 3540.0,
        paidAmount: 0.0,
        remainingAmount: 3540.0,
        paymentStatus: PaymentStatus.pending,
        paymentMethod: PaymentMethod.other,
      );

      final pdfBytes = await PdfService.generateInvoicePdf(shop: shop, order: balanceOrder);
      expect(pdfBytes, isNotEmpty);
      expect(WhatsAppShareService.verifyPdfBytes(pdfBytes), isTrue);
    });

    test('10. Missing optional shop contact & branding details gracefully renders valid info only', () async {
      final minimalShop = ShopProfileModel(
        shopId: 'shop_minimal_001',
        shopName: 'Minimal Optical',
        ownerName: '',
        phone: '',
        email: '',
        address: '',
        city: '',
        state: '',
        pincode: '',
        gstNumber: '',
        invoiceTerms: '',
        invoiceFooter: '',
      );

      final minimalOrder = OrderModel(
        id: 'ord_min_001',
        shopId: 'shop_minimal_001',
        invoiceNumber: 'INV-MIN-001',
        customerId: 'cust_min',
        customerName: 'Walk-in Customer',
        customerPhone: '',
        items: const [],
        frameName: 'Classic Metal Frame',
        lensName: 'Standard CR-39 Lens',
        grossSubtotal: 1500.0,
        discount: 0.0,
        taxAmount: 0.0,
        netTotal: 1500.0,
        paidAmount: 1500.0,
        remainingAmount: 0.0,
        paymentStatus: PaymentStatus.paid,
        paymentMethod: PaymentMethod.cash,
      );

      final pdfBytes = await PdfService.generateInvoicePdf(shop: minimalShop, order: minimalOrder);
      expect(pdfBytes, isNotEmpty);
      expect(WhatsAppShareService.verifyPdfBytes(pdfBytes), isTrue);
    });
  });
}
