import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:optical_shop/core/utils/regional_formatter.dart';
import 'package:optical_shop/data/models/customer_model.dart';
import 'package:optical_shop/data/models/order_model.dart';
import 'package:optical_shop/features/dashboard/dashboard_screen.dart';
import 'package:optical_shop/providers/app_state_provider.dart';

class _GraphScaleTestAppStateNotifier extends AppStateNotifier {
  final List<CustomerModel> initialCustomers;
  final List<OrderModel> initialOrders;

  _GraphScaleTestAppStateNotifier({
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

void _assertNoAxisTextOverlap(WidgetTester tester) {
  final chartTextFinder = find.descendant(
    of: find.byType(BarChart),
    matching: find.byType(Text),
  );
  final elements = chartTextFinder.evaluate().toList();
  expect(elements, isNotEmpty);

  final rects = <Rect>[];
  final labels = <String>[];
  for (final element in elements) {
    final widget = element.widget as Text;
    final box = element.renderObject as RenderBox?;
    if (box == null || !box.hasSize || box.size.isEmpty) continue;
    final topLeft = box.localToGlobal(Offset.zero);
    rects.add(topLeft & box.size);
    labels.add(widget.data ?? '');
  }

  for (var i = 0; i < rects.length; i++) {
    for (var j = i + 1; j < rects.length; j++) {
      expect(
        rects[i].overlaps(rects[j]),
        isFalse,
        reason:
            'Chart labels "${labels[i]}" (${rects[i]}) and "${labels[j]}" (${rects[j]}) overlap visually',
      );
    }
  }
}

({List<CustomerModel> customers, List<OrderModel> orders}) _generate12500Dataset() {
  const total = 12500;
  final now = DateTime.now();
  // Anchor inside the middle of the current day to stay within all 7 IST buckets reliably.
  final anchor = DateTime(now.year, now.month, now.day, 12, 0);
  final customers = <CustomerModel>[];
  final orders = <OrderModel>[];

  for (var i = 0; i < total; i++) {
    final dayOffset = i % 7;
    final ts = anchor.subtract(Duration(days: dayOffset));
    final padded = (i + 1).toString().padLeft(5, '0');
    final custId = 'cust_g_$padded';
    final phone = (9100000000 + i).toString();
    final name = 'Customer $padded';

    final isCancelled = i % 10 == 0;
    final isPartial = !isCancelled && i % 3 == 0;
    final totalCost = isPartial ? 5000.0 : 3500.0;
    final paidAmount = isCancelled
        ? 1000.0
        : (isPartial ? 2000.0 : 3500.0);
    final refundedAmount = isCancelled ? 1000.0 : 0.0;
    final remaining = isCancelled ? 0.0 : (totalCost - paidAmount);

    customers.add(
      CustomerModel(
        id: custId,
        shopId: 'shop_graph_10k',
        name: name,
        phone: phone,
        whatsApp: phone,
        createdAt: ts,
        totalSpent: isCancelled ? 0.0 : totalCost,
        totalOrdersCount: 1,
        outstandingBalance: remaining,
      ),
    );

    orders.add(
      OrderModel(
        id: 'ord_g_$padded',
        shopId: 'shop_graph_10k',
        invoiceNumber: 'INV-G-$padded',
        customerId: custId,
        customerName: name,
        customerPhone: phone,
        grossSubtotal: totalCost,
        taxAmount: 0.0,
        netTotal: totalCost,
        totalCost: totalCost,
        advancePaid: paidAmount,
        balanceDue: remaining,
        paidAmount: paidAmount,
        remainingAmount: remaining,
        refundedAmount: refundedAmount,
        paymentStatus: isCancelled
            ? PaymentStatus.refunded
            : (isPartial ? PaymentStatus.partiallyPaid : PaymentStatus.paid),
        paymentMethod: PaymentMethod.upi,
        status: isCancelled
            ? OrderStatus.cancelled
            : (isPartial ? OrderStatus.confirmed : OrderStatus.delivered),
        deliveryStatus: isCancelled
            ? DeliveryStatus.cancelled
            : (isPartial ? DeliveryStatus.inLab : DeliveryStatus.delivered),
        orderDate: ts,
        items: const [],
      ),
    );
  }

  return (customers: customers, orders: orders);
}

void main() {
  setUpAll(() async {
    await RegionalFormatter.ensureInitialized();
  });

  group('10k+ Customer Graph Formatting & Clean Dashboard Layout Tests', () {
    test('1. Compact formatters & nice axis scale prevent crore/10k label clutter', () {
      expect(RegionalFormatter.formatCount(10000), '10,000');
      expect(RegionalFormatter.formatCount(12500), '12,500');

      expect(RegionalFormatter.formatCompactCount(0), '0');
      expect(RegionalFormatter.formatCompactCount(850), '850');
      expect(RegionalFormatter.formatCompactCount(10000), '10K');
      expect(RegionalFormatter.formatCompactCount(12500), '12.5K');
      expect(RegionalFormatter.formatCompactCount(125000), '1.25L');

      expect(RegionalFormatter.formatCompactAxisCurrency(0), '₹0');
      expect(RegionalFormatter.formatCompactAxisCurrency(15000), '₹15K');
      expect(RegionalFormatter.formatCompactAxisCurrency(3200000), '₹32L');
      expect(RegionalFormatter.formatCompactAxisCurrency(20500000), '₹2.05Cr');
      expect(RegionalFormatter.formatCompactAxisCurrency(140000000), '₹14Cr');

      final revScale = RegionalFormatter.computeNiceAxisScale(32000000);
      expect(revScale.interval, 10000000);
      expect(revScale.maxY, 40000000);
      expect(revScale.maxY / revScale.interval, lessThanOrEqualTo(5));

      final custScale = RegionalFormatter.computeNiceAxisScale(12500);
      expect(custScale.maxY, greaterThan(12500));
      expect(custScale.maxY / custScale.interval, lessThanOrEqualTo(5));
    });

    testWidgets('2. Desktop Dashboard renders 12,500 customers & crore-scale graph cleanly with zero axis label overlap', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final data = _generate12500Dataset();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStateProvider.overrideWith(
              () => _GraphScaleTestAppStateNotifier(
                initialCustomers: data.customers,
                initialOrders: data.orders,
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DashboardScreen(
                onOpenNewSale: () {},
                onNavigate: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Summary tiles format 12,500 cleanly without overflow
      expect(find.text('12,500'), findsWidgets);
      expect(find.text('Revenue Analytics'), findsOneWidget);

      // Verify compact Y-axis currency ticks (never raw millions integers) & zero overlap
      final chartTexts = tester
          .widgetList<Text>(
            find.descendant(of: find.byType(BarChart), matching: find.byType(Text)),
          )
          .map((t) => t.data ?? '')
          .toList();
      expect(chartTexts.any((t) => t.contains('₹') && (t.contains('L') || t.contains('Cr') || t.contains('K'))), isTrue);
      expect(chartTexts.any((t) => RegExp(r'^\d{7,}$').hasMatch(t)), isFalse);
      _assertNoAxisTextOverlap(tester);

      // Toggle graph metric from Revenue -> Customers cleanly
      final custToggle = find.text('Customers');
      await tester.ensureVisible(custToggle);
      await tester.tap(custToggle);
      await tester.pumpAndSettle();

      expect(find.text('Customer Growth'), findsOneWidget);
      final custChartTexts = tester
          .widgetList<Text>(
            find.descendant(of: find.byType(BarChart), matching: find.byType(Text)),
          )
          .map((t) => t.data ?? '')
          .toList();
      expect(custChartTexts.any((t) => t.contains('K')), isTrue);
      _assertNoAxisTextOverlap(tester);

      // Switch period Weekly -> Monthly for 12,500 customers (max bucket 12.5K)
      final weeklyDropdown = find.text('Weekly');
      await tester.ensureVisible(weeklyDropdown);
      await tester.tap(weeklyDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Monthly').last);
      await tester.pumpAndSettle();

      expect(find.text('Customer Growth'), findsOneWidget);
      _assertNoAxisTextOverlap(tester);
    });

    testWidgets('3. Mobile Dashboard (375x812) renders 12,500 customers graph and KPIs with zero overflow or clutter', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final data = _generate12500Dataset();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStateProvider.overrideWith(
              () => _GraphScaleTestAppStateNotifier(
                initialCustomers: data.customers,
                initialOrders: data.orders,
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DashboardScreen(
                onOpenNewSale: () {},
                onNavigate: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Revenue Analytics'), findsOneWidget);
      _assertNoAxisTextOverlap(tester);

      final custToggle = find.text('Customers');
      await tester.ensureVisible(custToggle);
      await tester.tap(custToggle);
      await tester.pumpAndSettle();

      expect(find.text('Customer Growth'), findsOneWidget);
      _assertNoAxisTextOverlap(tester);
    });
  });
}
