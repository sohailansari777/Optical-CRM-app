import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:optical_shop/core/utils/regional_formatter.dart';
import 'package:optical_shop/data/models/customer_model.dart';
import 'package:optical_shop/data/models/order_model.dart';
import 'package:optical_shop/features/customers/customers_screen.dart';
import 'package:optical_shop/features/invoices/invoices_screen.dart';
import 'package:optical_shop/features/sales/sales_dashboard_screen.dart';
import 'package:optical_shop/providers/app_state_provider.dart';

class _ScaleTestAppStateNotifier extends AppStateNotifier {
  final List<CustomerModel> initialCustomers;
  final List<OrderModel> initialOrders;

  _ScaleTestAppStateNotifier({
    required this.initialCustomers,
    required this.initialOrders,
  });

  @override
  AppState build() {
    final base = super.build();
    return base.copyWith(
      customers: initialCustomers,
      orders: initialOrders,
    );
  }
}

class _ScaleDataset {
  final List<CustomerModel> customers;
  final List<OrderModel> orders;

  const _ScaleDataset({
    required this.customers,
    required this.orders,
  });
}

_ScaleDataset _generate10kDataset({DateTime? anchorDate}) {
  const totalCustomers = 10000;
  const fullPaidCount = 4000;
  const partialPaidCount = 3500;
  const cancelledCount = 1500;

  final now = anchorDate ?? DateTime.now();
  final customers = <CustomerModel>[];
  final orders = <OrderModel>[];

  for (var i = 0; i < totalCustomers; i++) {
    final padded = (i + 1).toString().padLeft(5, '0');
    final customerId = 'cust_10k_$padded';
    final orderId = 'ord_10k_$padded';
    final name = 'Customer $padded';
    final phone = (9000000000 + i).toString();
    final inv = 'INV-10K-$padded';

    double total = 0;
    double paid = 0;
    double remaining = 0;
    double refunded = 0;
    double totalSpent = 0;
    PaymentStatus paymentStatus;
    OrderStatus status;
    DeliveryStatus deliveryStatus;
    PaymentMethod method;
    OrderCancellationModel? cancellation;

    if (i < fullPaidCount) {
      total = 3000.0;
      paid = 3000.0;
      remaining = 0.0;
      totalSpent = 3000.0;
      paymentStatus = PaymentStatus.paid;
      status = OrderStatus.delivered;
      deliveryStatus = DeliveryStatus.delivered;
      method = PaymentMethod.upi;
    } else if (i < fullPaidCount + partialPaidCount) {
      total = 5000.0;
      paid = 2000.0;
      remaining = 3000.0;
      totalSpent = 5000.0;
      paymentStatus = PaymentStatus.partiallyPaid;
      status = OrderStatus.confirmed;
      deliveryStatus = DeliveryStatus.inLab;
      method = PaymentMethod.cash;
    } else if (i < fullPaidCount + partialPaidCount + cancelledCount) {
      total = 4000.0;
      paid = 1000.0;
      remaining = 0.0;
      refunded = 1000.0;
      totalSpent = 0.0;
      paymentStatus = PaymentStatus.refunded;
      status = OrderStatus.cancelled;
      deliveryStatus = DeliveryStatus.cancelled;
      method = PaymentMethod.cash;
      cancellation = OrderCancellationModel(
        cancelledAt: now,
        cancelledBy: 'Owner',
        reason: 'Cancelled in 10k dataset',
        refundAmount: 1000.0,
        actualLoss: 0.0,
      );
    } else {
      total = 2500.0;
      paid = 0.0;
      remaining = 2500.0;
      totalSpent = 2500.0;
      paymentStatus = PaymentStatus.pending;
      status = OrderStatus.confirmed;
      deliveryStatus = DeliveryStatus.pending;
      method = PaymentMethod.cash;
    }

    customers.add(
      CustomerModel(
        id: customerId,
        shopId: 'shop_scale_10k',
        name: name,
        phone: phone,
        whatsApp: phone,
        email: 'cust$padded@example.com',
        createdAt: now,
        totalSpent: totalSpent,
        totalOrdersCount: 1,
        outstandingBalance: remaining,
      ),
    );

    orders.add(
      OrderModel(
        id: orderId,
        shopId: 'shop_scale_10k',
        invoiceNumber: inv,
        customerId: customerId,
        customerName: name,
        customerPhone: phone,
        frameName: 'Titan Edge',
        lensName: 'Blue Cut Lens',
        items: [
          OrderItemModel(
            id: 'item_$padded',
            title: 'Titan Edge Frame',
            category: 'Frame',
            price: total,
            quantity: 1,
          ),
        ],
        grossSubtotal: total,
        discount: 0.0,
        taxAmount: 0.0,
        netTotal: total,
        totalCost: total,
        advancePaid: paid,
        balanceDue: remaining,
        paidAmount: paid,
        remainingAmount: remaining,
        refundedAmount: refunded,
        paymentStatus: paymentStatus,
        paymentMethod: method,
        status: status,
        deliveryStatus: deliveryStatus,
        orderDate: now,
        cancellation: cancellation,
      ),
    );
  }

  return _ScaleDataset(customers: customers, orders: orders);
}

void main() {
  setUpAll(() async {
    await RegionalFormatter.ensureInitialized();
  });

  group('10,000 Customer Scale & Partial/Full/Cancelled State Tests', () {
    test('1. Handles 10,000 customers & orders in AppState KPIs and executes Partial->Full Paid, Partial->Cancelled, Full->PendingRefund->Refunded', () async {
      final dataset = _generate10kDataset();
      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(
            () => _ScaleTestAppStateNotifier(
              initialCustomers: dataset.customers,
              initialOrders: dataset.orders,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final initialState = container.read(appStateProvider);
      expect(initialState.customers.length, 10000);
      expect(initialState.orders.length, 10000);

      // Verify baseline 10k metrics in a single read
      // Active valid today sales: 4000*3000 + 3500*5000 + 1000*2500 = 32,000,000
      expect(initialState.todaySales, 32000000.0);
      expect(initialState.todayOrdersCount, 8500);
      // Collected: 4000*3000 + 3500*2000 + 1500*1000 = 20,500,000
      expect(initialState.amountCollected, 20500000.0);
      // Outstanding: 3500*3000 + 1000*2500 = 13,000,000
      expect(initialState.outstandingBalance, 13000000.0);
      expect(initialState.pendingPayments, 13000000.0);

      final notifier = container.read(appStateProvider.notifier);

      // Situation A: Customer #10001 -> Partial Paid (2000 of 6000) -> Full Paid (pay remaining 4000)
      final custA = CustomerModel(
        id: 'cust_live_a',
        shopId: 'shop_scale_10k',
        name: 'Aarav Live Partial',
        phone: '9888800001',
        whatsApp: '9888800001',
      );
      expect(notifier.addCustomer(custA), isTrue);

      final now = DateTime.now();
      final orderA = OrderModel(
        id: 'ord_live_a',
        shopId: 'shop_scale_10k',
        invoiceNumber: 'INV-LIVE-A',
        customerId: custA.id,
        customerName: custA.name,
        customerPhone: custA.phone,
        grossSubtotal: 6000.0,
        taxAmount: 0.0,
        netTotal: 6000.0,
        totalCost: 6000.0,
        advancePaid: 2000.0,
        balanceDue: 4000.0,
        paidAmount: 2000.0,
        remainingAmount: 4000.0,
        paymentStatus: PaymentStatus.partiallyPaid,
        paymentMethod: PaymentMethod.upi,
        orderDate: now,
        items: const [],
      );
      notifier.createOrder(orderA);

      var stateAfterA1 = container.read(appStateProvider);
      var custStateA1 = stateAfterA1.customers.firstWhere((c) => c.id == custA.id);
      expect(custStateA1.outstandingBalance, 4000.0);
      expect(stateAfterA1.outstandingBalance, 13004000.0);

      final paySuccess = await notifier.recordPayment(
        orderA.id,
        4000.0,
        paymentMethod: 'upi',
        notes: 'Settled remaining ₹4,000',
      );
      expect(paySuccess, isTrue);

      var stateAfterA2 = container.read(appStateProvider);
      var orderStateA2 = stateAfterA2.orders.firstWhere((o) => o.id == orderA.id);
      var custStateA2 = stateAfterA2.customers.firstWhere((c) => c.id == custA.id);
      expect(orderStateA2.paidAmount, 6000.0);
      expect(orderStateA2.remainingAmount, 0.0);
      expect(orderStateA2.paymentStatus, PaymentStatus.paid);
      expect(custStateA2.outstandingBalance, 0.0);
      expect(stateAfterA2.outstandingBalance, 13000000.0);

      // Situation B: Customer #10002 -> Partial Paid (1500 of 5000) -> Cancelled with ₹1000 refund & ₹500 lab loss
      final custB = CustomerModel(
        id: 'cust_live_b',
        shopId: 'shop_scale_10k',
        name: 'Bhavna Live Cancelled',
        phone: '9888800002',
        whatsApp: '9888800002',
      );
      expect(notifier.addCustomer(custB), isTrue);

      final orderB = OrderModel(
        id: 'ord_live_b',
        shopId: 'shop_scale_10k',
        invoiceNumber: 'INV-LIVE-B',
        customerId: custB.id,
        customerName: custB.name,
        customerPhone: custB.phone,
        grossSubtotal: 5000.0,
        taxAmount: 0.0,
        netTotal: 5000.0,
        totalCost: 5000.0,
        advancePaid: 1500.0,
        balanceDue: 3500.0,
        paidAmount: 1500.0,
        remainingAmount: 3500.0,
        paymentStatus: PaymentStatus.partiallyPaid,
        paymentMethod: PaymentMethod.cash,
        orderDate: now,
        items: const [],
      );
      notifier.createOrder(orderB);

      final cancelBSuccess = await notifier.cancelOrder(
        orderB.id,
        reason: 'Customer cancelled custom lens',
        refundAmount: 1000.0,
        nonRefundableCharge: 500.0,
        incurredCost: 500.0,
      );
      expect(cancelBSuccess, isTrue);

      var stateAfterB = container.read(appStateProvider);
      var orderStateB = stateAfterB.orders.firstWhere((o) => o.id == orderB.id);
      var custStateB = stateAfterB.customers.firstWhere((c) => c.id == custB.id);
      expect(orderStateB.isCancelled, isTrue);
      expect(orderStateB.remainingAmount, 0.0);
      expect(orderStateB.refundedAmount, 1000.0);
      expect(custStateB.outstandingBalance, 0.0);

      // Situation C: Customer #10003 -> Full Paid (4000) -> Cancelled with Pending Refund -> Later Settled
      final custC = CustomerModel(
        id: 'cust_live_c',
        shopId: 'shop_scale_10k',
        name: 'Chirag Full Cancelled',
        phone: '9888800003',
        whatsApp: '9888800003',
      );
      expect(notifier.addCustomer(custC), isTrue);

      final orderC = OrderModel(
        id: 'ord_live_c',
        shopId: 'shop_scale_10k',
        invoiceNumber: 'INV-LIVE-C',
        customerId: custC.id,
        customerName: custC.name,
        customerPhone: custC.phone,
        grossSubtotal: 4000.0,
        taxAmount: 0.0,
        netTotal: 4000.0,
        totalCost: 4000.0,
        advancePaid: 4000.0,
        balanceDue: 0.0,
        paidAmount: 4000.0,
        remainingAmount: 0.0,
        paymentStatus: PaymentStatus.paid,
        paymentMethod: PaymentMethod.card,
        orderDate: now,
        items: const [],
      );
      notifier.createOrder(orderC);

      final cancelCSuccess = await notifier.cancelOrder(
        orderC.id,
        reason: 'Frame out of stock after payment',
        refundAmount: 4000.0,
        refundPending: true,
      );
      expect(cancelCSuccess, isTrue);

      var stateAfterC1 = container.read(appStateProvider);
      var orderStateC1 = stateAfterC1.orders.firstWhere((o) => o.id == orderC.id);
      expect(orderStateC1.isCancelled, isTrue);
      expect(orderStateC1.paymentStatus, PaymentStatus.refundPending);
      expect(orderStateC1.pendingRefundAmount, 4000.0);
      expect(orderStateC1.refundedAmount, 0.0);

      final refundCSuccess = await notifier.issueRefund(
        orderC.id,
        4000.0,
        reason: 'Settled card refund',
        paymentMethod: 'bank_transfer',
      );
      expect(refundCSuccess, isTrue);

      var stateAfterC2 = container.read(appStateProvider);
      var orderStateC2 = stateAfterC2.orders.firstWhere((o) => o.id == orderC.id);
      expect(orderStateC2.paymentStatus, PaymentStatus.refunded);
      expect(orderStateC2.pendingRefundAmount, 0.0);
      expect(orderStateC2.refundedAmount, 4000.0);

      // Reconcile final 10,003 customer & order state:
      // todaySales unchanged at 32,000,000 + 6,000 (live A) = 32,006,000 (live B & C excluded as cancelled)
      expect(stateAfterC2.todaySales, 32006000.0);
      expect(stateAfterC2.todayOrdersCount, 8501);
      // amountCollected = 20,500,000 + 6000 + 1500 + 4000 = 20,511,500
      expect(stateAfterC2.amountCollected, 20511500.0);
      // outstandingBalance back to 13,000,000 (A paid full, B & C cancelled)
      expect(stateAfterC2.outstandingBalance, 13000000.0);
    });

    testWidgets('2. CustomersScreen renders & filters 10,000 customers rapidly without O(N*M) freeze', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dataset = _generate10kDataset();
      final sw = Stopwatch()..start();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStateProvider.overrideWith(
              () => _ScaleTestAppStateNotifier(
                initialCustomers: dataset.customers,
                initialOrders: dataset.orders,
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 1280,
                height: 900,
                child: CustomersScreen(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      sw.stop();

      expect(sw.elapsedMilliseconds, lessThan(5000));
      expect(find.text('Customer 00001'), findsOneWidget);

      // Search by exact 10k customer mobile number -> narrows cleanly to 1 entry
      await tester.enterText(find.byType(TextField), '9000008765');
      await tester.pumpAndSettle();
      expect(find.text('Customer 08766'), findsOneWidget);
      expect(find.text('Customer 00001'), findsNothing);

      // Clear search and verify Cancelled status dropdown works with O(M) indexing
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();

      await tester.tap(find.text('All Statuses'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelled').last);
      await tester.pumpAndSettle();

      // Cohort 3 starts at index 7500 -> Customer 07501
      expect(find.text('Customer 07501'), findsOneWidget);
      expect(find.text('Customer 00001'), findsNothing);
    });

    testWidgets('3. InvoicesScreen renders & filters 10,000 orders cleanly with Both invoice buttons', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dataset = _generate10kDataset();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStateProvider.overrideWith(
              () => _ScaleTestAppStateNotifier(
                initialCustomers: dataset.customers,
                initialOrders: dataset.orders,
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 1280,
                height: 900,
                child: InvoicesScreen(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('INV-10K-00001'), findsOneWidget);
      expect(find.text('With Power'), findsWidgets);
      expect(find.text('Without Power'), findsWidgets);

      // Filter by Partially Paid -> Cohort 2 starts at INV-10K-04001
      await tester.tap(find.widgetWithText(ChoiceChip, 'Partially Paid'));
      await tester.pumpAndSettle();
      expect(find.textContaining('INV-10K-04001'), findsOneWidget);
      expect(find.textContaining('INV-10K-00001'), findsNothing);

      // Filter by Cancelled -> Cohort 3 starts at INV-10K-07501
      await tester.tap(find.widgetWithText(ChoiceChip, 'Cancelled'));
      await tester.pumpAndSettle();
      expect(find.textContaining('INV-10K-07501'), findsOneWidget);
      expect(find.textContaining('INV-10K-04001'), findsNothing);
    });

    testWidgets('4. SalesDashboardScreen paginates 10,000 orders cleanly while keeping full totals accurate', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dataset = _generate10kDataset();
      final sw = Stopwatch()..start();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStateProvider.overrideWith(
              () => _ScaleTestAppStateNotifier(
                initialCustomers: dataset.customers,
                initialOrders: dataset.orders,
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SalesDashboardScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      sw.stop();

      expect(sw.elapsedMilliseconds, lessThan(5000));

      // Verify full 10,000 records total & pagination UI
      expect(find.text('TOTAL (10000 records)'), findsOneWidget);
      expect(find.text('Showing 1–50 of 10000 records'), findsOneWidget);
      expect(find.text('Page 1 of 200'), findsOneWidget);
      expect(find.text('INV-10K-00001'), findsOneWidget);
      expect(find.text('INV-10K-00051'), findsNothing);

      // Navigate to Page 2
      final nextBtn = find.widgetWithText(OutlinedButton, 'Next');
      await tester.ensureVisible(nextBtn);
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();

      expect(find.text('Showing 51–100 of 10000 records'), findsOneWidget);
      expect(find.text('Page 2 of 200'), findsOneWidget);
      expect(find.text('INV-10K-00051'), findsOneWidget);
      expect(find.text('INV-10K-00001'), findsNothing);

      // Filter to Cancelled -> 1500 records (30 pages), resets to Page 1
      final cancelledChip = find.widgetWithText(ChoiceChip, 'Cancelled');
      await tester.ensureVisible(cancelledChip);
      await tester.tap(cancelledChip);
      await tester.pumpAndSettle();

      expect(find.text('TOTAL (1500 records)'), findsOneWidget);
      expect(find.text('Showing 1–50 of 1500 records'), findsOneWidget);
      expect(find.text('Page 1 of 30'), findsOneWidget);
      expect(find.text('INV-10K-07501'), findsOneWidget);
    });
  });
}
