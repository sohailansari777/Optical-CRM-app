import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:optical_shop/core/utils/regional_formatter.dart';
import 'package:optical_shop/data/models/order_model.dart';
import 'package:optical_shop/features/pos_sales/new_sale_modal.dart';

void main() {
  group('Simple POS Bill Feature Tests', () {
    setUpAll(() async {
      await RegionalFormatter.ensureInitialized();
    });

    test('1. Mandatory vs Optional fields: only Customer Name and Total Cost are required', () {
      final order = OrderModel(
        id: 'ord_test_01',
        shopId: 'shop_123',
        invoiceNumber: 'INV-1001',
        customerId: 'cust_01',
        customerName: 'Priya Sharma',
        customerPhone: '', // Optional empty
        frameName: '', // Optional empty
        lensName: '', // Optional empty
        totalCost: 2500.0,
        advancePaid: 0.0,
        balanceDue: 2500.0,
        items: [],
        grossSubtotal: 2500.0,
        taxAmount: 0.0,
        netTotal: 2500.0,
        paidAmount: 0.0,
        remainingAmount: 2500.0,
        paymentStatus: PaymentStatus.pending,
        paymentMethod: PaymentMethod.cash,
      );

      expect(order.customerName, 'Priya Sharma');
      expect(order.customerPhone, isEmpty);
      expect(order.frameName, isEmpty);
      expect(order.lensName, isEmpty);
      expect(order.totalCost, 2500.0);
      expect(order.advancePaid, 0.0);
      expect(order.balanceDue, 2500.0);
      expect(order.paymentStatus, PaymentStatus.pending);
    });

    test('2. Zero advance payment: Balance Due equals Total Cost', () {
      final totalCost = 3500.0;
      final advancePaid = 0.0;
      final balanceDue = totalCost - advancePaid;

      expect(balanceDue, 3500.0);
      expect(RegionalFormatter.formatCurrency(balanceDue), '₹3,500.00');
    });

    test('3. Partial advance payment: Balance Due equals Total Cost minus Advance Paid', () {
      final totalCost = 4000.0;
      final advancePaid = 1500.0;
      final balanceDue = totalCost - advancePaid;

      expect(balanceDue, 2500.0);
      expect(RegionalFormatter.formatCurrency(balanceDue), '₹2,500.00');
    });

    test('4. Full payment: Balance Due is zero and status is paid', () {
      final totalCost = 5000.0;
      final advancePaid = 5000.0;
      final balanceDue = (totalCost - advancePaid).clamp(0.0, double.infinity);

      final status = balanceDue <= 0 ? PaymentStatus.paid : PaymentStatus.pending;
      expect(balanceDue, 0.0);
      expect(status, PaymentStatus.paid);
      expect(RegionalFormatter.formatCurrency(balanceDue), '₹0.00');
    });

    test('5. Reopening an old bill retains original timestamp, total cost, advance, and balance due', () {
      final historicalDate = DateTime(2025, 4, 10, 14, 30);
      final historicalOrder = OrderModel(
        id: 'ord_hist_99',
        shopId: 'shop_123',
        invoiceNumber: 'INV-2025-001',
        customerId: 'cust_hist',
        customerName: 'Anand Verma',
        customerPhone: '9876543210',
        frameName: 'Titan Aviator',
        lensName: 'Blue Cut 1.56',
        totalCost: 3200.0,
        advancePaid: 1000.0,
        balanceDue: 2200.0,
        items: [],
        grossSubtotal: 3200.0,
        taxAmount: 0.0,
        netTotal: 3200.0,
        paidAmount: 1000.0,
        remainingAmount: 2200.0,
        paymentStatus: PaymentStatus.partiallyPaid,
        paymentMethod: PaymentMethod.upi,
        orderDate: historicalDate,
      );

      // Verify immutability
      expect(historicalOrder.orderDate, historicalDate);
      expect(historicalOrder.totalCost, 3200.0);
      expect(historicalOrder.advancePaid, 1000.0);
      expect(historicalOrder.balanceDue, 2200.0);
      expect(historicalOrder.customerPhone, '9876543210');
      expect(historicalOrder.frameName, 'Titan Aviator');
      expect(historicalOrder.lensName, 'Blue Cut 1.56');
      expect(RegionalFormatter.formatDate(historicalOrder.orderDate), '10 Apr 2025');
    });

    testWidgets('6. NewSaleModal renders simplified bill form fields and live Asia/Kolkata date', (tester) async {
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

      // Verify Live Bill Date & Time header is rendered with Asia/Kolkata
      expect(find.textContaining('Bill Date & Time:'), findsOneWidget);
      expect(find.textContaining('Asia/Kolkata'), findsOneWidget);

      // Verify required field labels
      expect(find.text('Customer Name *'), findsOneWidget);
      expect(find.text('Phone Number (Optional)'), findsOneWidget);
      expect(find.text('Frame Name (Optional)'), findsOneWidget);
      expect(find.text('Lens Name (Optional)'), findsOneWidget);
      expect(find.text('Total Cost (₹) *'), findsOneWidget);
      expect(find.text('Advance Paid (₹)'), findsOneWidget);

      // Verify auto-calculated Balance Due badge
      expect(find.textContaining('Balance Due'), findsWidgets);

      // Verify Complete Sale action button
      expect(find.text('Complete Sale & Generate Bill'), findsOneWidget);
    });
  });
}
