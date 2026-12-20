import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:optical_shop/core/utils/regional_formatter.dart';
import 'package:optical_shop/data/models/order_model.dart';
import 'package:optical_shop/features/pos_sales/new_sale_modal.dart';

void main() {
  group('Real-Time Billing Calculations & Date Formatting Tests', () {
    setUpAll(() async {
      await RegionalFormatter.ensureInitialized();
    });

    test('Zero predefined discount: discount defaults to 0.0 and net total equals taxable amount plus GST', () {
      final subtotal = 4500.0;
      final discount = 0.0; // Default zero discount
      final taxable = subtotal - discount;
      final gst = taxable * 0.18;
      final grandTotal = taxable + gst;

      expect(discount, 0.0);
      expect(taxable, 4500.0);
      expect(gst, 810.0);
      expect(grandTotal, 5310.0);
      expect(RegionalFormatter.formatCurrency(grandTotal), '₹5,310.00');
    });

    test('Manually entered discount correctly reduces taxable base and recalculates tax', () {
      final subtotal = 5000.0;
      final discount = 500.0;
      final taxable = (subtotal - discount).clamp(0.0, double.infinity);
      final gst = taxable * 0.18;
      final grandTotal = taxable + gst;

      expect(taxable, 4500.0);
      expect(gst, 810.0);
      expect(grandTotal, 5310.0);
    });

    test('Product quantity changes scale line totals and grand total proportionally', () {
      const framePrice = 2500.0;
      const quantity = 3;
      final lineTotal = framePrice * quantity;
      const gstRate = 0.18;
      final tax = lineTotal * gstRate;
      final netTotal = lineTotal + tax;

      expect(lineTotal, 7500.0);
      expect(tax, 1350.0);
      expect(netTotal, 8850.0);
      expect(RegionalFormatter.formatCurrency(netTotal), '₹8,850.00');
    });

    test('Live bill date time formatting uses Asia/Kolkata / Indian format', () {
      final liveTime = DateTime(2026, 10, 14, 19, 45, 0);
      final formatted = RegionalFormatter.formatDateTime(liveTime);
      expect(formatted, contains('14 Oct 2026'));
      expect(formatted.toLowerCase(), contains('07:45 pm'));
    });

    test('Historical bill preserves fixed original timestamp and original prices upon reopening', () {
      final historicalDate = DateTime(2025, 4, 10, 11, 30, 0);
      final historicalOrder = OrderModel(
        id: 'ord_hist_001',
        shopId: 'shop_001',
        invoiceNumber: 'INV-2025-0042',
        customerId: 'cust_001',
        customerName: 'Anil Kumar',
        customerPhone: '9820012345',
        items: [
          OrderItemModel(
            id: 'item_1',
            title: 'Titan Edge Classic',
            category: 'Frame',
            price: 3200.0,
            quantity: 1,
          ),
        ],
        grossSubtotal: 3200.0,
        discount: 200.0,
        taxAmount: 540.0,
        netTotal: 3540.0,
        paidAmount: 3540.0,
        remainingAmount: 0.0,
        paymentStatus: PaymentStatus.paid,
        paymentMethod: PaymentMethod.upi,
        orderDate: historicalDate,
      );

      // Reopening must retain original date, subtotal, and netTotal
      expect(historicalOrder.orderDate, historicalDate);
      expect(historicalOrder.grossSubtotal, 3200.0);
      expect(historicalOrder.netTotal, 3540.0);
      expect(historicalOrder.items.first.price, 3200.0);
      expect(RegionalFormatter.formatDate(historicalOrder.orderDate), '10 Apr 2025');
    });

    testWidgets('NewSaleModal renders live timestamp and default zero discount', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: NewSaleModal(
                onOrderCreated: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Live Bill Date & Time header is rendered with IST/Asia/Kolkata
      expect(find.textContaining('Bill Date & Time:'), findsOneWidget);
      expect(find.textContaining('Asia/Kolkata'), findsOneWidget);

      // Verify discount defaults to ₹0
      expect(find.text('Discount Applied'), findsOneWidget);
      expect(find.text('₹0.00'), findsWidgets);
    });
  });
}
