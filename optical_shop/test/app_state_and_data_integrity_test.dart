import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:optical_shop/app/app_shell.dart';
import 'package:optical_shop/providers/app_state_provider.dart';
import 'package:optical_shop/data/models/customer_model.dart';
import 'package:optical_shop/data/models/frame_model.dart';
import 'package:optical_shop/data/models/order_model.dart';
import 'package:optical_shop/data/models/user_model.dart';
import 'fixtures/test_seed_data.dart';

void main() {
  test('Production AppState starts completely empty with zero dummy data', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final state = container.read(appStateProvider);
    expect(state.customers, isEmpty);
    expect(state.frames, isEmpty);
    expect(state.lensSections, isEmpty);
    expect(state.orders, isEmpty);
    expect(state.templates, isEmpty);
    expect(state.campaigns, isEmpty);
    expect(state.stockLogs, isEmpty);
    expect(state.shopProfile.shopId, isEmpty);
  });

  testWidgets('AppShell renders cleanly across all tabs when user/shop/data are empty', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AppShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dashboard'), findsWidgets);

    for (final tab in [
      'Customers',
      'Sales & Orders',
      'Frames Inventory',
      'Lens Spreadsheet',
      'Stock & Logs',
      'Invoices & PDF',
      'WhatsApp Marketing',
      'Revenue Reports',
      'Staff Roles',
      'Shop Settings',
    ]) {
      final item = find.text(tab);
      await tester.ensureVisible(item.first);
      await tester.tap(item.first);
      await tester.pumpAndSettle();
    }
  });

  group('Data Integrity & Business Rules Invariant Tests', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(TestSeedAppStateNotifier.new),
        ],
      );
    });

    tearDown(() {
      container.dispose();
    });

    test('Seed dataset has 5 fictional customers with valid, unique contacts', () {
      final state = container.read(appStateProvider);
      expect(state.customers.length, 5);

      final phoneSet = <String>{};
      final emailSet = <String>{};
      for (var c in state.customers) {
        expect(c.id, isNotEmpty);
        expect(c.name, isNotEmpty);
        expect(c.phone, isNotEmpty);
        expect(c.email, contains('@example.com')); // Reserved fictional domain
        expect(phoneSet.add(c.phone), isTrue, reason: 'Phones must be unique in seed data');
        expect(emailSet.add(c.email), isTrue, reason: 'Emails must be unique in seed data');
      }
    });

    test('Seed dataset has 5 sample frames with consistent pricing and stock', () {
      final state = container.read(appStateProvider);
      expect(state.frames.length, 5);

      final skuSet = <String>{};
      for (var f in state.frames) {
        expect(f.name, isNotEmpty);
        expect(f.brand, isNotEmpty);
        expect(f.sku, isNotEmpty);
        expect(f.sellingPrice, greaterThan(f.purchasePrice));
        expect(skuSet.add(f.sku), isTrue, reason: 'SKUs must be unique');
      }

      // Check low stock frame alert state
      final lowStockFrame = state.frames.firstWhere((f) => f.sku == 'TT401-SLV');
      expect(lowStockFrame.stockQuantity, 2);
      expect(lowStockFrame.minimumStock, 4);
      expect(lowStockFrame.isLowStock, isTrue);
    });

    test('Seed orders reference valid customers and products with mathematically consistent balances', () {
      final state = container.read(appStateProvider);
      expect(state.orders.length, 3);

      for (var o in state.orders) {
        // Customer reference integrity
        final customerExists = state.customers.any((c) => c.id == o.customerId);
        expect(customerExists, isTrue, reason: 'Order must reference existing customer');

        // Balances consistency: paid + remaining = netTotal
        expect((o.paidAmount + o.remainingAmount - o.netTotal).abs(), lessThan(0.01));

        // Tax calculation: 18% of (grossSubtotal - discount)
        final taxable = o.grossSubtotal - o.discount;
        final expectedTax = taxable * 0.18;
        expect((o.taxAmount - expectedTax).abs(), lessThan(0.01));
        expect((o.netTotal - (taxable + expectedTax)).abs(), lessThan(0.01));

        // Payment status integrity
        if (o.remainingAmount == 0.0) {
          expect(o.paymentStatus, PaymentStatus.paid);
        } else if (o.paidAmount > 0.0) {
          expect(o.paymentStatus, PaymentStatus.partiallyPaid);
        }
      }
    });

    test('Customer totalSpent and totalOrdersCount strictly match recorded orders', () {
      final state = container.read(appStateProvider);

      for (var c in state.customers) {
        final customerOrders = state.orders.where((o) => o.customerId == c.id).toList();
        final expectedOrdersCount = customerOrders.length;
        final expectedSpent = customerOrders.fold<double>(0.0, (sum, o) => sum + o.paidAmount);

        expect(c.totalOrdersCount, expectedOrdersCount, reason: 'Order count must match for ${c.name}');
        expect((c.totalSpent - expectedSpent).abs(), lessThan(0.01), reason: 'Total spent must match for ${c.name}');
      }
    });

    test('Stock changes agree with recorded stock movement logs', () {
      final state = container.read(appStateProvider);

      // Verify sm_01 (Ray-Ban Classic Wayfarer: 15 -> 14)
      final rbLog = state.stockLogs.firstWhere((l) => l.id == 'sm_01');
      expect(rbLog.previousStock, 15);
      expect(rbLog.newStock, 14);
      expect(rbLog.quantityChange, -1);
      final rbFrame = state.frames.firstWhere((f) => f.name == 'Ray-Ban Classic Wayfarer');
      expect(rbFrame.stockQuantity, 14);

      // Verify sm_02 (Oakley Pitchman R: 3 -> 13)
      final oakleyLog = state.stockLogs.firstWhere((l) => l.id == 'sm_02');
      expect(oakleyLog.previousStock, 3);
      expect(oakleyLog.newStock, 13);
      expect(oakleyLog.quantityChange, 10);
      final oakleyFrame = state.frames.firstWhere((f) => f.name == 'Oakley Pitchman R');
      expect(oakleyFrame.stockQuantity, 13);
    });

    test('Duplicate prevention rejects customer with identical phone number', () {
      final notifier = container.read(appStateProvider.notifier);
      final existingPhone = container.read(appStateProvider).customers.first.phone;

      final duplicateCustomer = CustomerModel(
        id: 'cust_dup_test',
        shopId: 'shop_eye_con_01',
        name: 'Duplicate Test Person',
        phone: existingPhone,
        whatsApp: existingPhone,
      );

      final added = notifier.addCustomer(duplicateCustomer);
      expect(added, isFalse);

      final count = container.read(appStateProvider).customers.where((c) => c.phone == existingPhone).length;
      expect(count, 1);
    });

    test('Duplicate prevention rejects frame with identical SKU', () {
      final notifier = container.read(appStateProvider.notifier);
      final existingSku = container.read(appStateProvider).frames.first.sku;

      final duplicateFrame = FrameModel(
        id: 'frame_dup_test',
        shopId: 'shop_eye_con_01',
        name: 'Another Wayfarer Duplicate',
        brand: 'Ray-Ban',
        seriesNumber: 'RB-999',
        sku: existingSku,
        color: 'Black',
        type: 'Full Rim',
        size: '53-17-140',
        purchasePrice: 3200.0,
        sellingPrice: 5500.0,
        stockQuantity: 10,
      );

      final added = notifier.addFrame(duplicateFrame);
      expect(added, isFalse);

      final count = container.read(appStateProvider).frames.where((f) => f.sku == existingSku).length;
      expect(count, 1);
    });

    test('Order creation decrements frame inventory stock and updates customer totals', () {
      final notifier = container.read(appStateProvider.notifier);
      final targetCustomer = container.read(appStateProvider).customers.firstWhere((c) => c.id == 'cust_103');
      final targetFrame = container.read(appStateProvider).frames.firstWhere((f) => f.sku == 'RB5228-BLK');
      final initialStock = targetFrame.stockQuantity;
      final initialSpent = targetCustomer.totalSpent;
      final initialOrders = targetCustomer.totalOrdersCount;

      final newOrder = OrderModel(
        id: 'ord_new_test',
        shopId: 'shop_eye_con_01',
        invoiceNumber: 'INV-NEW-99',
        customerId: targetCustomer.id,
        customerName: targetCustomer.name,
        customerPhone: targetCustomer.phone,
        grossSubtotal: 5500.0,
        discount: 0.0,
        taxAmount: 990.0,
        netTotal: 6490.0,
        paidAmount: 6490.0,
        remainingAmount: 0.0,
        paymentStatus: PaymentStatus.paid,
        paymentMethod: PaymentMethod.upi,
        orderDate: DateTime.now(),
        items: [
          OrderItemModel(id: 'it1', title: 'Ray-Ban Classic Wayfarer (RB5228-BLK)', category: 'Frame', price: 5500.0),
        ],
      );

      notifier.createOrder(newOrder);

      final updatedState = container.read(appStateProvider);
      // Frame stock decremented by 1
      final updatedFrame = updatedState.frames.firstWhere((f) => f.sku == 'RB5228-BLK');
      expect(updatedFrame.stockQuantity, initialStock - 1);

      // Customer stats updated
      final updatedCustomer = updatedState.customers.firstWhere((c) => c.id == targetCustomer.id);
      expect(updatedCustomer.totalOrdersCount, initialOrders + 1);
      expect(updatedCustomer.totalSpent, initialSpent + 6490.0);

      // Stock movement logged
      expect(updatedState.stockLogs.first.action, 'SALE');
      expect(updatedState.stockLogs.first.productName, updatedFrame.name);
      expect(updatedState.stockLogs.first.quantityChange, -1);
      expect(updatedState.stockLogs.first.previousStock, initialStock);
      expect(updatedState.stockLogs.first.newStock, initialStock - 1);
    });

    test('clearDataForNewSession wipes runtime state cleanly without dummy data', () {
      final notifier = container.read(appStateProvider.notifier);

      expect(container.read(appStateProvider).customers.length, 5);

      notifier.switchRole(UserRole.staff);
      expect(container.read(appStateProvider).currentUser.role, UserRole.staff);

      notifier.clearDataForNewSession();

      final clearedState = container.read(appStateProvider);
      expect(clearedState.customers, isEmpty);
      expect(clearedState.frames, isEmpty);
      expect(clearedState.lensSections, isEmpty);
      expect(clearedState.orders, isEmpty);
      expect(clearedState.templates, isEmpty);
      expect(clearedState.campaigns, isEmpty);
      expect(clearedState.stockLogs, isEmpty);
    });
  });
}
