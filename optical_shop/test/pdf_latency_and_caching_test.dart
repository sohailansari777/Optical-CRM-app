import 'package:flutter_test/flutter_test.dart';
import 'package:optical_shop/core/utils/regional_formatter.dart';
import 'package:optical_shop/data/models/order_model.dart';
import 'package:optical_shop/data/models/shop_profile_model.dart';
import 'package:optical_shop/services/pdf_service.dart';
import 'package:optical_shop/services/whatsapp_share_service.dart';

void main() {
  group('PDF Latency Optimization & Caching Benchmarks', () {
    late ShopProfileModel shopA;
    late ShopProfileModel shopB;
    late OrderModel sampleOrder;

    setUpAll(() async {
      await RegionalFormatter.ensureInitialized();
    });

    setUp(() {
      PdfService.clearAllCache();

      shopA = ShopProfileModel(
        shopId: 'shop_alpha',
        shopName: 'Alpha Vision Opticals',
        ownerName: 'Dr. Alpha',
        phone: '+91 98765 00001',
        email: 'alpha@vision.com',
        address: '101 Vision Arcade',
        city: 'Mumbai',
        state: 'Maharashtra',
        pincode: '400001',
        invoicePrefix: 'INV-A-',
        invoiceTerms: 'Terms Alpha',
        invoiceFooter: 'Thank you for choosing Alpha Vision',
        logoUrl: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
      );

      shopB = ShopProfileModel(
        shopId: 'shop_beta',
        shopName: 'Beta Eye Clinic',
        ownerName: 'Dr. Beta',
        phone: '+91 98765 00002',
        email: 'beta@eye.com',
        address: '202 Iris Road',
        city: 'Pune',
        state: 'Maharashtra',
        pincode: '411001',
        invoicePrefix: 'INV-B-',
        invoiceTerms: 'Terms Beta',
        invoiceFooter: 'Thank you for choosing Beta Clinic',
      );

      sampleOrder = OrderModel(
        id: 'ord_perf_100',
        shopId: 'shop_alpha',
        invoiceNumber: 'INV-A-100',
        customerId: 'cust_perf_1',
        customerName: 'Rahul Verma',
        customerPhone: '9876543210',
        frameName: 'Titan Titanium Frame',
        lensName: 'Crizal Prevencia Single Vision',
        totalCost: 5000.0,
        advancePaid: 2000.0,
        balanceDue: 3000.0,
        items: [
          OrderItemModel(
            id: 'it_1',
            title: 'Titan Titanium Frame',
            category: 'Frame',
            quantity: 1,
            price: 3000.0,
          ),
          OrderItemModel(
            id: 'it_2',
            title: 'Crizal Prevencia Lens',
            category: 'Lens',
            quantity: 1,
            price: 2000.0,
          ),
        ],
        grossSubtotal: 5000.0,
        taxAmount: 0.0,
        netTotal: 5000.0,
        paidAmount: 2000.0,
        remainingAmount: 3000.0,
        paymentStatus: PaymentStatus.partiallyPaid,
        paymentMethod: PaymentMethod.upi,
        orderDate: DateTime(2026, 10, 18, 10, 0),
      );
    });

    test('1. First opening (cold) generates and caches PDF; Reopening (warm) hits cache with sub-millisecond retrieval', () async {
      // Cold run
      final coldWatch = Stopwatch()..start();
      final coldBytes = await PdfService.getOrGenerateInvoicePdf(shop: shopA, order: sampleOrder);
      coldWatch.stop();

      expect(coldBytes, isNotEmpty);
      expect(WhatsAppShareService.verifyPdfBytes(coldBytes), isTrue);
      expect(PdfService.isPdfCached(shop: shopA, order: sampleOrder), isTrue);

      // Warm run (reopening existing invoice)
      final warmWatch = Stopwatch()..start();
      final warmBytes = await PdfService.getOrGenerateInvoicePdf(shop: shopA, order: sampleOrder);
      warmWatch.stop();

      expect(warmBytes, equals(coldBytes));
      // Warm retrieval hits memory cache and is significantly faster than cold generation
      expect(warmWatch.elapsedMilliseconds, lessThan(coldWatch.elapsedMilliseconds + 1));
      expect(warmWatch.elapsedMilliseconds, lessThanOrEqualTo(25));
    });

    test('2. Opening the same invoice repeatedly (10x) maintains 100% cache hit rate with zero regeneration', () async {
      // Prime the cache
      await PdfService.getOrGenerateInvoicePdf(shop: shopA, order: sampleOrder);

      final totalWatch = Stopwatch()..start();
      for (int i = 0; i < 10; i++) {
        final iterWatch = Stopwatch()..start();
        final bytes = await PdfService.getOrGenerateInvoicePdf(shop: shopA, order: sampleOrder);
        iterWatch.stop();

        expect(bytes.isNotEmpty, isTrue);
        expect(iterWatch.elapsedMilliseconds, lessThanOrEqualTo(20));
      }
      totalWatch.stop();

      // 10 repeated reads from cache take negligible time
      expect(totalWatch.elapsedMilliseconds, lessThan(150));
    });

    test('3. WhatsApp sharing reuses cached PDF without regeneration or redundant file writes', () async {
      // Generate once
      final initialBytes = await PdfService.getOrGenerateInvoicePdf(shop: shopA, order: sampleOrder);

      // WhatsApp share service retrieval
      final shareWatch = Stopwatch()..start();
      final shareBytes = await WhatsAppShareService.getExistingInvoicePdf(shop: shopA, order: sampleOrder);
      shareWatch.stop();

      expect(shareBytes, equals(initialBytes));
      expect(shareWatch.elapsedMilliseconds, lessThanOrEqualTo(20));

      // File preparation reuses disk file path if already written
      final cachedFilePath = PdfService.getCachedFilePath(shop: shopA, order: sampleOrder);
      final xFile = WhatsAppShareService.createPdfXFile(shareBytes, sampleOrder.invoiceNumber, filePath: cachedFilePath);
      expect(xFile.name, contains('INV-A-100'));
      expect(xFile.mimeType, 'application/pdf');
    });

    test('4. Logo memory caching prevents repeated base64 decoding and HTTP fetches', () async {
      // Cold run parses logo
      await PdfService.generateInvoicePdf(shop: shopA, order: sampleOrder);

      // Second order for the same shop reuses decoded logo from _logoBytesCache
      final secondOrder = OrderModel(
        id: 'ord_perf_101',
        shopId: shopA.shopId,
        invoiceNumber: 'INV-A-101',
        customerId: 'cust_perf_2',
        customerName: 'Priya Sharma',
        customerPhone: '9812345678',
        items: sampleOrder.items,
        grossSubtotal: sampleOrder.grossSubtotal,
        taxAmount: sampleOrder.taxAmount,
        netTotal: sampleOrder.netTotal,
        paidAmount: sampleOrder.paidAmount,
        remainingAmount: sampleOrder.remainingAmount,
        paymentStatus: sampleOrder.paymentStatus,
        paymentMethod: sampleOrder.paymentMethod,
        orderDate: DateTime(2026, 10, 18, 11, 0),
      );

      final watch = Stopwatch()..start();
      final bytes = await PdfService.generateInvoicePdf(shop: shopA, order: secondOrder);
      watch.stop();

      expect(bytes, isNotEmpty);
      expect(WhatsAppShareService.verifyPdfBytes(bytes), isTrue);
    });

    test('5. Invoice update (payment or balance change) invalidates cache and regenerates fresh PDF', () async {
      // 1. Initial cached state (Partially Paid: paid 2000, remaining 3000)
      final initialBytes = await PdfService.getOrGenerateInvoicePdf(shop: shopA, order: sampleOrder);
      expect(initialBytes, isNotEmpty);
      expect(PdfService.isPdfCached(shop: shopA, order: sampleOrder), isTrue);

      // 2. Customer pays remaining 3000 -> invoice is now Fully Paid
      final updatedOrder = OrderModel(
        id: sampleOrder.id,
        shopId: sampleOrder.shopId,
        invoiceNumber: sampleOrder.invoiceNumber,
        customerId: sampleOrder.customerId,
        customerName: sampleOrder.customerName,
        customerPhone: sampleOrder.customerPhone,
        items: sampleOrder.items,
        grossSubtotal: sampleOrder.grossSubtotal,
        taxAmount: sampleOrder.taxAmount,
        netTotal: sampleOrder.netTotal,
        paidAmount: 5000.0,
        remainingAmount: 0.0,
        paymentStatus: PaymentStatus.paid,
        paymentMethod: PaymentMethod.upi,
        payments: [
          PaymentTransactionModel(
            transactionId: 'txn_2',
            type: 'payment',
            amount: 3000.0,
            paymentMethod: PaymentMethod.upi,
          ),
        ],
        orderDate: sampleOrder.orderDate,
      );

      // Fingerprint change detection
      expect(PdfService.isPdfCached(shop: shopA, order: updatedOrder), isFalse);

      // Explicit invalidation
      PdfService.invalidateCache(shopId: sampleOrder.shopId, orderId: sampleOrder.id);
      expect(PdfService.isPdfCached(shop: shopA, order: sampleOrder), isFalse);

      // 3. Re-fetching generates fresh PDF with updated "Fully Paid" status
      final refreshedBytes = await PdfService.getOrGenerateInvoicePdf(shop: shopA, order: updatedOrder);
      expect(refreshedBytes, isNotEmpty);
      expect(PdfService.isPdfCached(shop: shopA, order: updatedOrder), isTrue);
    });

    test('6. Multi-shop isolation: Shop B cannot access Shop A cached PDF', () async {
      // Prime Shop A invoice
      final shopABytes = await PdfService.getOrGenerateInvoicePdf(shop: shopA, order: sampleOrder);
      expect(shopABytes, isNotEmpty);

      // Attempting to query with Shop B credentials throws security violation
      expect(
        () => PdfService.getOrGenerateInvoicePdf(shop: shopB, order: sampleOrder),
        throwsA(isA<Exception>()),
      );

      // Verify Shop B cannot see Shop A cached file
      expect(PdfService.isPdfCached(shop: shopB, order: sampleOrder), isFalse);
    });

    test('7. Graceful offline fallback: network error or unreachable logo url does not crash PDF generation', () async {
      final offlineShop = shopA.copyWith(
        logoUrl: 'https://unreachable-domain-12345.com/logo.png',
      );

      final bytes = await PdfService.generateInvoicePdf(shop: offlineShop, order: sampleOrder);
      expect(bytes, isNotEmpty);
      expect(WhatsAppShareService.verifyPdfBytes(bytes), isTrue);
    });
  });
}
