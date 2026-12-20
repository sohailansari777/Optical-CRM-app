import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:optical_shop/core/utils/regional_formatter.dart';
import 'package:optical_shop/data/models/customer_model.dart';
import 'package:optical_shop/data/models/order_model.dart';
import 'package:optical_shop/data/models/prescription_model.dart';
import 'package:optical_shop/features/customers/customer_details_screen.dart';

void main() {
  setUpAll(() async {
    await RegionalFormatter.ensureInitialized();
  });

  group('Customer Details Purchase/Bill Cards Redesign Tests', () {
    final sampleCustomer = CustomerModel(
      id: 'cust_test_101',
      shopId: 'shop_1',
      name: 'Rohan Sharma',
      phone: '9876543210',
      whatsApp: '9876543210',
      email: 'rohan@example.com',
      address: 'Shop 4, MG Road',
      city: 'Mumbai',
    );

    final orderWithRx = OrderModel(
      id: 'ord_101',
      shopId: 'shop_1',
      invoiceNumber: 'INV-2026-0007',
      customerId: 'cust_test_101',
      customerName: 'Rohan Sharma',
      customerPhone: '9876543210',
      frameName: 'Ray-Ban Aviator RB3025',
      lensName: 'Crizal Alize UV 1.56',
      items: [
        OrderItemModel(id: 'i1', title: 'Ray-Ban Aviator RB3025', category: 'Frame', price: 4500, quantity: 1),
        OrderItemModel(id: 'i2', title: 'Crizal Alize UV 1.56', category: 'Lens', price: 2500, quantity: 1),
      ],
      grossSubtotal: 7000.0,
      discount: 500.0,
      taxAmount: 1170.0,
      netTotal: 7670.0,
      paidAmount: 5000.0,
      remainingAmount: 2670.0,
      paymentStatus: PaymentStatus.partiallyPaid,
      paymentMethod: PaymentMethod.upi,
      status: OrderStatus.confirmed,
      orderDate: DateTime(2026, 10, 16, 11, 30),
      prescription: PrescriptionModel(
        id: 'rx_101',
        customerId: 'cust_test_101',
        rightEye: EyeMetrics(
          sph: '+1.25',
          cyl: '-0.75',
          axis: '90',
          add: '+2.00',
          vision: '6/6',
          pd: '63',
        ),
        leftEye: EyeMetrics(
          sph: '-0.50',
          cyl: '0.00',
          axis: '180',
          add: '+2.00',
          vision: '6/7',
          pd: '63',
        ),
        doctorName: 'Dr. A. Mehta',
        date: DateTime(2026, 10, 16),
      ),
    );

    final orderWithoutRx = OrderModel(
      id: 'ord_102',
      shopId: 'shop_1',
      invoiceNumber: 'INV-2026-0008',
      customerId: 'cust_test_101',
      customerName: 'Rohan Sharma',
      customerPhone: '9876543210',
      frameName: 'Titan Titanium Rimless',
      lensName: 'Blue Cut Polycarbonate',
      items: [
        OrderItemModel(id: 'i3', title: 'Titan Titanium Rimless', category: 'Frame', price: 3200, quantity: 1),
      ],
      grossSubtotal: 3200.0,
      discount: 0.0,
      taxAmount: 576.0,
      netTotal: 3776.0,
      paidAmount: 3776.0,
      remainingAmount: 0.0,
      paymentStatus: PaymentStatus.paid,
      paymentMethod: PaymentMethod.cash,
      status: OrderStatus.delivered,
      orderDate: DateTime(2026, 10, 15, 16, 45),
      prescription: null, // No prescription recorded
    );

    testWidgets('1. Displays frame name, lens name, and invoice number without any frame image or old descriptive text', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: CustomerDetailsScreen(
              customer: sampleCustomer,
              initialOrders: [orderWithRx],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Left Section
      expect(find.text('INV-2026-0007'), findsOneWidget);
      expect(find.text('Frame: Ray-Ban Aviator RB3025'), findsOneWidget);
      expect(find.text('Lens: Crizal Alize UV 1.56'), findsOneWidget);

      // Verify that no image widgets exist inside the purchase card
      expect(find.byType(Image), findsNothing);

      // Verify that old descriptive text or doctor labels are NOT in the left section
      expect(find.textContaining('Dr. A. Mehta'), findsNothing);
      expect(find.textContaining('Optometrist'), findsNothing);
    });

    testWidgets('2. Displays compact lens power prescription table with columns Eye, SPH, CYL, Axis (°), Vision, ADD and rows RE, LE', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: CustomerDetailsScreen(
              customer: sampleCustomer,
              initialOrders: [orderWithRx],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Middle Section Panel Table Headers
      expect(find.text('LENS POWER'), findsOneWidget);
      expect(find.text('Eye'), findsOneWidget);
      expect(find.text('SPH'), findsOneWidget);
      expect(find.text('CYL'), findsOneWidget);
      expect(find.text('Axis (°)'), findsOneWidget);
      expect(find.text('Vision'), findsOneWidget);
      expect(find.text('ADD'), findsOneWidget);

      // Verify Row Labels
      expect(find.text('RE'), findsOneWidget);
      expect(find.text('LE'), findsOneWidget);

      // Verify Exact Preserved Signs, Axis, and Precision
      expect(find.text('+1.25'), findsOneWidget);
      expect(find.text('-0.75'), findsOneWidget);
      expect(find.text('90'), findsOneWidget); // RE Axis
      expect(find.text('180'), findsOneWidget); // LE Axis
      expect(find.text('6/6'), findsOneWidget);
      expect(find.text('+2.00'), findsNWidgets(2)); // Both RE and LE have +2.00 ADD

      expect(find.text('-0.50'), findsOneWidget);
      expect(find.text('0.00'), findsOneWidget);
      expect(find.text('6/7'), findsOneWidget);
    });

    testWidgets('3. Displays clean "Prescription not recorded" empty state when order has no prescription', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: CustomerDetailsScreen(
              customer: sampleCustomer,
              initialOrders: [orderWithoutRx],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Left Section
      expect(find.text('INV-2026-0008'), findsOneWidget);
      expect(find.text('Frame: Titan Titanium Rimless'), findsOneWidget);
      expect(find.text('Lens: Blue Cut Polycarbonate'), findsOneWidget);

      // Verify Middle Section Empty State
      expect(find.text('Prescription not recorded'), findsOneWidget);
      expect(find.text('LENS POWER'), findsNothing);
      expect(find.text('SPH'), findsNothing);
    });

    testWidgets('4. Displays status badges, Total and Paid formatted in INR', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: CustomerDetailsScreen(
              customer: sampleCustomer,
              initialOrders: [orderWithRx],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Right Section: Status badges
      expect(find.text('CONFIRMED'), findsOneWidget);
      expect(find.text('PARTIAL'), findsOneWidget);

      // Right Section: Currency
      expect(find.text('Total: ₹7,670.00'), findsOneWidget);
      expect(find.text('Paid: ₹5,000.00'), findsOneWidget);
      expect(find.text('Due: ₹2,670.00'), findsOneWidget);
    });

    testWidgets('5. Responsive layout adapts cleanly on narrower screen without overflow', (tester) async {
      tester.view.physicalSize = const Size(500, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: CustomerDetailsScreen(
              customer: sampleCustomer,
              initialOrders: [orderWithRx],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // No overflow errors
      expect(tester.takeException(), isNull);
      expect(find.text('INV-2026-0007'), findsOneWidget);
      expect(find.text('LENS POWER'), findsOneWidget);
      expect(find.text('+1.25'), findsOneWidget);
      expect(find.text('Total: ₹7,670.00'), findsOneWidget);
    });

    testWidgets('6. Legacy records without Axis display cleanly and preserve blank values as dashes without inventing axis', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      final legacyOrder = OrderModel(
        id: 'ord_legacy',
        shopId: 'shop_1',
        invoiceNumber: 'INV-2025-0001',
        customerId: 'cust_test_101',
        customerName: 'Rohan Sharma',
        customerPhone: '9876543210',
        items: [],
        grossSubtotal: 2000.0,
        discount: 0.0,
        taxAmount: 0.0,
        netTotal: 2000.0,
        paidAmount: 2000.0,
        remainingAmount: 0.0,
        paymentStatus: PaymentStatus.paid,
        paymentMethod: PaymentMethod.cash,
        status: OrderStatus.completed,
        orderDate: DateTime(2025, 5, 10),
        prescription: PrescriptionModel(
          id: 'rx_legacy',
          customerId: 'cust_test_101',
          rightEye: EyeMetrics(
            sph: '+2.50',
            cyl: '-1.00',
            axis: '', // Empty legacy axis
            add: '+1.50',
            vision: '6/6',
            pd: '62',
          ),
          leftEye: EyeMetrics(
            sph: '+2.00',
            cyl: '',
            axis: '', // Empty legacy axis
            add: '+1.50',
            vision: '6/9',
            pd: '62',
          ),
          doctorName: 'Dr. Legacy',
          date: DateTime(2025, 5, 10),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: CustomerDetailsScreen(
              customer: sampleCustomer,
              initialOrders: [legacyOrder],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('INV-2025-0001'), findsOneWidget);
      expect(find.text('Axis (°)'), findsOneWidget);
      expect(find.text('+2.50'), findsOneWidget);
      // Empty axis fields render as dashes '—'
      expect(find.text('—'), findsWidgets);
    });
  });
}
