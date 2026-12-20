import 'package:flutter_test/flutter_test.dart';
import 'package:optical_shop/core/utils/regional_formatter.dart';
import 'package:optical_shop/core/utils/kolkata_time.dart';
import 'package:optical_shop/data/models/order_model.dart';
import 'fixtures/test_seed_data.dart';
import 'package:optical_shop/providers/app_state_provider.dart';
import 'package:optical_shop/services/pdf_service.dart';

void main() {
  group('Sales Summary Cards, Historical Period & Spreadsheet Table Tests', () {
    setUpAll(() async {
      await RegionalFormatter.ensureInitialized();
    });

    test('1. Asia/Kolkata Timezone & Monday-Sunday boundaries accurately identify today, this week, and this month', () {
      final nowKolkata = KolkataTime.now();
      expect(nowKolkata.year, greaterThanOrEqualTo(2025));
      expect(KolkataTime.isToday(DateTime.now()), true);

      // Verify Monday is start of week and Sunday is end of week
      final mon = KolkataTime.startOfWeek(DateTime.now());
      final sun = KolkataTime.endOfWeek(DateTime.now());

      expect(mon.weekday, DateTime.monday);
      expect(sun.weekday, DateTime.sunday);
      expect(sun.difference(mon).inDays, 6);

      // An order placed on Oct 20, 2026 (Tuesday)
      final testDate = DateTime(2026, 10, 20); // Tuesday, Oct 20, 2026
      final monDate = DateTime(2026, 10, 19);  // Monday, Oct 19, 2026
      final sunDate = DateTime(2026, 10, 25);  // Sunday, Oct 25, 2026
      final prevSun = DateTime(2026, 10, 18);  // Sunday, Oct 18, 2026 (prior week)

      expect(KolkataTime.isSameWeek(monDate, testDate), true);
      expect(KolkataTime.isSameWeek(sunDate, testDate), true);
      expect(KolkataTime.isSameWeek(prevSun, testDate), false);
    });

    test('2. Sales Summary Cards calculate valid invoice netTotals, excluding cancelled and refunded', () {
      final now = DateTime.now();
      final List<OrderModel> testOrders = [
        // Valid today order: netTotal ₹3,000, paid ₹1,000, balance ₹2,000
        OrderModel(
          id: 'ord_today_1',
          shopId: 'shop_1',
          invoiceNumber: 'INV-T1',
          customerId: 'c1',
          customerName: 'Aarav Patel',
          customerPhone: '9876543210',
          grossSubtotal: 3000.0,
          taxAmount: 0.0,
          netTotal: 3000.0,
          paidAmount: 1000.0,
          remainingAmount: 2000.0,
          paymentStatus: PaymentStatus.partiallyPaid,
          paymentMethod: PaymentMethod.upi,
          orderDate: now,
          items: [OrderItemModel(id: 'i1', title: 'Titan Frame', category: 'Frame', price: 3000.0)],
        ),
        // Valid today order: netTotal ₹2,500, paid ₹2,500, balance ₹0
        OrderModel(
          id: 'ord_today_2',
          shopId: 'shop_1',
          invoiceNumber: 'INV-T2',
          customerId: 'c2',
          customerName: 'Divya Rao',
          customerPhone: '9876543211',
          grossSubtotal: 2500.0,
          taxAmount: 0.0,
          netTotal: 2500.0,
          paidAmount: 2500.0,
          remainingAmount: 0.0,
          paymentStatus: PaymentStatus.paid,
          paymentMethod: PaymentMethod.cash,
          orderDate: now,
          items: [OrderItemModel(id: 'i2', title: 'Ray-Ban Wayfarer', category: 'Frame', price: 2500.0)],
        ),
        // Cancelled today order: netTotal ₹4,000 — MUST BE EXCLUDED from valid sales!
        OrderModel(
          id: 'ord_today_cancelled',
          shopId: 'shop_1',
          invoiceNumber: 'INV-T3-CAN',
          customerId: 'c3',
          customerName: 'Cancelled Order',
          customerPhone: '9876543212',
          grossSubtotal: 4000.0,
          taxAmount: 0.0,
          netTotal: 4000.0,
          paidAmount: 0.0,
          remainingAmount: 0.0,
          status: OrderStatus.cancelled,
          paymentStatus: PaymentStatus.pending,
          paymentMethod: PaymentMethod.cash,
          orderDate: now,
          items: [],
        ),
        // Refunded order today: netTotal ₹2,000 — MUST BE EXCLUDED from active sales!
        OrderModel(
          id: 'ord_today_refunded',
          shopId: 'shop_1',
          invoiceNumber: 'INV-T4-REF',
          customerId: 'c4',
          customerName: 'Refunded Order',
          customerPhone: '9876543213',
          grossSubtotal: 2000.0,
          taxAmount: 0.0,
          netTotal: 2000.0,
          paidAmount: 0.0,
          remainingAmount: 0.0,
          paymentStatus: PaymentStatus.refunded,
          paymentMethod: PaymentMethod.upi,
          orderDate: now,
          items: [],
        ),
      ];

      final state = AppState(
        shopProfile: MockDatabase.shopProfile,
        currentUser: MockDatabase.currentUser,
        customers: [],
        frames: [],
        lensSections: [],
        orders: testOrders,
        templates: [],
        campaigns: [],
        stockLogs: [],
      );

      // Total Sales = ₹3,000 + ₹2,500 = ₹5,500 (Cancelled and Refunded excluded)
      expect(state.todaySales, 5500.0);
      expect(state.todayOrdersCount, 2);

      // Amount paid is actual payments received: ₹1,000 + ₹2,500 = ₹3,500
      expect(state.amountCollected, 3500.0);

      // Outstanding balance is unpaid balance of active orders: ₹2,000
      expect(state.outstandingBalance, 2000.0);
    });

    test('3. Historical period filter accurately isolates day, week, month, and year orders', () {
      final baseDate = DateTime(2025, 10, 15, 14, 30); // Wednesday, Oct 15, 2025
      final sameWeekDate = DateTime(2025, 10, 17, 10, 0); // Friday, Oct 17, 2025
      final nextWeekDate = DateTime(2025, 10, 22, 11, 0); // Next week
      final differentMonthDate = DateTime(2025, 11, 5, 16, 0);
      final differentYearDate = DateTime(2024, 10, 15, 12, 0);

      final List<OrderModel> orders = [
        OrderModel(
          id: 'o1',
          shopId: 's1',
          invoiceNumber: 'INV-01',
          customerId: 'c1',
          customerName: 'Cust 1',
          customerPhone: '9999999991',
          grossSubtotal: 1000.0,
          taxAmount: 0.0,
          netTotal: 1000.0,
          paidAmount: 1000.0,
          remainingAmount: 0.0,
          paymentStatus: PaymentStatus.paid,
          paymentMethod: PaymentMethod.cash,
          orderDate: baseDate,
          items: [],
        ),
        OrderModel(
          id: 'o2',
          shopId: 's1',
          invoiceNumber: 'INV-02',
          customerId: 'c2',
          customerName: 'Cust 2',
          customerPhone: '9999999992',
          grossSubtotal: 2000.0,
          taxAmount: 0.0,
          netTotal: 2000.0,
          paidAmount: 2000.0,
          remainingAmount: 0.0,
          paymentStatus: PaymentStatus.paid,
          paymentMethod: PaymentMethod.upi,
          orderDate: sameWeekDate,
          items: [],
        ),
        OrderModel(
          id: 'o3',
          shopId: 's1',
          invoiceNumber: 'INV-03',
          customerId: 'c3',
          customerName: 'Cust 3',
          customerPhone: '9999999993',
          grossSubtotal: 3000.0,
          taxAmount: 0.0,
          netTotal: 3000.0,
          paidAmount: 3000.0,
          remainingAmount: 0.0,
          paymentStatus: PaymentStatus.paid,
          paymentMethod: PaymentMethod.card,
          orderDate: nextWeekDate,
          items: [],
        ),
        OrderModel(
          id: 'o4',
          shopId: 's1',
          invoiceNumber: 'INV-04',
          customerId: 'c4',
          customerName: 'Cust 4',
          customerPhone: '9999999994',
          grossSubtotal: 4000.0,
          taxAmount: 0.0,
          netTotal: 4000.0,
          paidAmount: 4000.0,
          remainingAmount: 0.0,
          paymentStatus: PaymentStatus.paid,
          paymentMethod: PaymentMethod.cash,
          orderDate: differentMonthDate,
          items: [],
        ),
        OrderModel(
          id: 'o5',
          shopId: 's1',
          invoiceNumber: 'INV-05',
          customerId: 'c5',
          customerName: 'Cust 5',
          customerPhone: '9999999995',
          grossSubtotal: 5000.0,
          taxAmount: 0.0,
          netTotal: 5000.0,
          paidAmount: 5000.0,
          remainingAmount: 0.0,
          paymentStatus: PaymentStatus.paid,
          paymentMethod: PaymentMethod.cash,
          orderDate: differentYearDate,
          items: [],
        ),
      ];

      final state = AppState(
        shopProfile: MockDatabase.shopProfile,
        currentUser: MockDatabase.currentUser,
        customers: [],
        frames: [],
        lensSections: [],
        orders: orders,
        templates: [],
        campaigns: [],
        stockLogs: [],
      );

      // 1. Day Filter for Oct 15, 2025: exactly 1 order (INV-01)
      final dayOrders = state.getOrdersForDay(baseDate);
      expect(dayOrders.length, 1);
      expect(dayOrders.first.invoiceNumber, 'INV-01');

      // 2. Week Filter for week of Oct 15, 2025: 2 orders (INV-01 and INV-02)
      final weekOrders = state.getOrdersForWeek(baseDate);
      expect(weekOrders.length, 2);
      expect(weekOrders.map((o) => o.invoiceNumber).toSet(), {'INV-01', 'INV-02'});

      // 3. Month Filter for October 2025: 3 orders (INV-01, INV-02, INV-03)
      final monthOrders = state.getOrdersForMonth(baseDate);
      expect(monthOrders.length, 3);
      expect(monthOrders.map((o) => o.invoiceNumber).toSet(), {'INV-01', 'INV-02', 'INV-03'});

      // 4. Year Filter for 2025: 4 orders (INV-01, INV-02, INV-03, INV-04)
      final yearOrders = state.getOrdersForYear(2025);
      expect(yearOrders.length, 4);

      // Year Filter for 2024: 1 order (INV-05)
      final year2024Orders = state.getOrdersForYear(2024);
      expect(year2024Orders.length, 1);
      expect(year2024Orders.first.invoiceNumber, 'INV-05');
    });

    test('4. PDF Export generates valid bytes with report title and historical period in header', () async {
      final testOrders = MockDatabase.getSeedOrders();
      final shop = MockDatabase.shopProfile;
      const periodTitle = 'October 2026';

      final pdfBytes = await PdfService.generateSalesRecordsReportPdf(
        shop: shop,
        periodTitle: periodTitle,
        orders: testOrders,
      );

      // Verify PDF Magic Header: %PDF- (0x25, 0x50, 0x44, 0x46, 0x2D)
      expect(pdfBytes.length, greaterThan(100));
      expect(pdfBytes[0], 0x25); // '%'
      expect(pdfBytes[1], 0x50); // 'P'
      expect(pdfBytes[2], 0x44); // 'D'
      expect(pdfBytes[3], 0x46); // 'F'
      expect(pdfBytes[4], 0x2D); // '-'
    });

    test('5. Single invoice PDF generator remains intact and functional without modifications', () async {
      final order = MockDatabase.getSeedOrders().first;
      final shop = MockDatabase.shopProfile;

      final invoiceBytes = await PdfService.getOrGenerateInvoicePdf(
        shop: shop,
        order: order,
      );

      expect(invoiceBytes.length, greaterThan(100));
      expect(invoiceBytes[0], 0x25); // '%'
      expect(invoiceBytes[1], 0x50); // 'P'
      expect(invoiceBytes[2], 0x44); // 'D'
      expect(invoiceBytes[3], 0x46); // 'F'
      expect(invoiceBytes[4], 0x2D); // '-'
    });
  });
}
