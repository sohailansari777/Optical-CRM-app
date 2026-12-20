import 'package:flutter_test/flutter_test.dart';
import 'package:optical_shop/core/utils/regional_formatter.dart';
import 'package:optical_shop/data/models/order_model.dart';
import 'package:optical_shop/data/models/customer_model.dart';

void main() {
  group('Revenue, Advance, Cancellation, Refund, & Loss Management Tests', () {
    setUpAll(() async {
      await RegionalFormatter.ensureInitialized();
    });

    test('1. ₹5,000 order with ₹1,000 advance: collected ₹1,000, balance ₹4,000, sale not completed', () {
      final order = OrderModel(
        id: 'ord_case_1',
        shopId: 'shop_1',
        invoiceNumber: 'INV-2026-001',
        customerId: 'cust_1',
        customerName: 'Rahul Mehta',
        customerPhone: '9876543210',
        paymentMethod: PaymentMethod.upi,
        totalCost: 5000.0,
        advancePaid: 1000.0,
        balanceDue: 4000.0,
        items: [],
        grossSubtotal: 5000.0,
        taxAmount: 0.0,
        netTotal: 5000.0,
        paidAmount: 1000.0,
        remainingAmount: 4000.0,
        paymentStatus: PaymentStatus.partiallyPaid,
        deliveryStatus: DeliveryStatus.inLab,
        status: OrderStatus.confirmed,
        payments: [
          PaymentTransactionModel(
            transactionId: 'pay_1',
            amount: 1000.0,
            date: DateTime.now(),
            paymentMethod: PaymentMethod.upi,
            type: 'advance',
            recordedBy: 'owner_1',
          ),
        ],
      );

      expect(order.netTotal, 5000.0);
      expect(order.paidAmount, 1000.0);
      expect(order.remainingAmount, 4000.0);
      expect(order.paymentStatus, PaymentStatus.partiallyPaid);
      expect(order.isCompletedSale, false); // Delivery status is inLab, not delivered
    });

    test('2. Customer pays remaining ₹4,000 and collects product: total payments ₹5,000, balance zero, completed sale counted', () {
      final order = OrderModel(
        id: 'ord_case_2',
        shopId: 'shop_1',
        invoiceNumber: 'INV-2026-002',
        customerId: 'cust_2',
        customerName: 'Anita Roy',
        customerPhone: '9876543211',
        paymentMethod: PaymentMethod.cash,
        totalCost: 5000.0,
        advancePaid: 1000.0,
        balanceDue: 0.0,
        items: [],
        grossSubtotal: 5000.0,
        taxAmount: 0.0,
        netTotal: 5000.0,
        paidAmount: 5000.0,
        remainingAmount: 0.0,
        paymentStatus: PaymentStatus.paid,
        deliveryStatus: DeliveryStatus.delivered,
        status: OrderStatus.completed,
        payments: [
          PaymentTransactionModel(
            transactionId: 'pay_1',
            amount: 1000.0,
            date: DateTime.now().subtract(const Duration(days: 2)),
            paymentMethod: PaymentMethod.upi,
            type: 'advance',
            recordedBy: 'owner_1',
          ),
          PaymentTransactionModel(
            transactionId: 'pay_2',
            amount: 4000.0,
            date: DateTime.now(),
            paymentMethod: PaymentMethod.cash,
            type: 'balance',
            recordedBy: 'owner_1',
          ),
        ],
      );

      expect(order.paidAmount, 5000.0);
      expect(order.remainingAmount, 0.0);
      expect(order.paymentStatus, PaymentStatus.paid);
      expect(order.deliveryStatus, DeliveryStatus.delivered);
      expect(order.isCompletedSale, true); // Now marked completed/delivered
      expect(order.payments.length, 2); // Both payments preserved in history
    });

    test('3. Customer cancels after ₹1,000 advance with full refund: net cash ₹0, excluded from completed sales', () {
      final order = OrderModel(
        id: 'ord_case_3',
        shopId: 'shop_1',
        invoiceNumber: 'INV-2026-003',
        customerId: 'cust_3',
        customerName: 'Vikram Singh',
        customerPhone: '9876543212',
        paymentMethod: PaymentMethod.cash,
        totalCost: 5000.0,
        advancePaid: 1000.0,
        balanceDue: 0.0,
        items: [],
        grossSubtotal: 5000.0,
        taxAmount: 0.0,
        netTotal: 5000.0,
        paidAmount: 1000.0,
        refundedAmount: 1000.0,
        remainingAmount: 0.0,
        paymentStatus: PaymentStatus.refunded,
        deliveryStatus: DeliveryStatus.cancelled,
        status: OrderStatus.cancelled,
        cancellation: OrderCancellationModel(
          cancelledAt: DateTime.now(),
          cancelledBy: 'owner_1',
          reason: 'Customer relocated',
          refundAmount: 1000.0,
          actualLoss: 0.0,
        ),
        payments: [
          PaymentTransactionModel(
            transactionId: 'pay_1',
            amount: 1000.0,
            date: DateTime.now().subtract(const Duration(days: 1)),
            paymentMethod: PaymentMethod.cash,
            type: 'advance',
            recordedBy: 'owner_1',
          ),
          PaymentTransactionModel(
            transactionId: 'ref_1',
            amount: 1000.0,
            date: DateTime.now(),
            paymentMethod: PaymentMethod.cash,
            type: 'refund',
            recordedBy: 'owner_1',
            notes: 'Customer relocated',
          ),
        ],
      );

      final netCash = order.paidAmount - order.refundedAmount;
      expect(netCash, 0.0);
      expect(order.isCancelled, true);
      expect(order.isCompletedSale, false); // Cancelled order is excluded
      expect(order.payments.where((p) => p.type == 'advance').length, 1);
      expect(order.payments.where((p) => p.type == 'refund').length, 1);
    });

    test('4. Customer cancels after ₹1,000 advance but refund is pending: refund is not deducted from cash yet', () {
      final order = OrderModel(
        id: 'ord_case_4',
        shopId: 'shop_1',
        invoiceNumber: 'INV-2026-004',
        customerId: 'cust_4',
        customerName: 'Sunita Patel',
        customerPhone: '9876543213',
        paymentMethod: PaymentMethod.cash,
        totalCost: 5000.0,
        advancePaid: 1000.0,
        balanceDue: 0.0,
        items: [],
        grossSubtotal: 5000.0,
        taxAmount: 0.0,
        netTotal: 5000.0,
        paidAmount: 1000.0,
        refundedAmount: 0.0, // Not paid yet!
        pendingRefundAmount: 1000.0,
        remainingAmount: 0.0,
        paymentStatus: PaymentStatus.refundPending,
        deliveryStatus: DeliveryStatus.cancelled,
        status: OrderStatus.cancelled,
        cancellation: OrderCancellationModel(
          cancelledAt: DateTime.now(),
          cancelledBy: 'owner_1',
          reason: 'Customer requested cancellation',
          refundAmount: 0.0,
          pendingRefundAmount: 1000.0,
          isRefundPending: true,
          actualLoss: 0.0,
        ),
      );

      final netCash = order.paidAmount - order.refundedAmount;
      expect(netCash, 1000.0); // Money is still with the shop!
      expect(order.pendingRefundAmount, 1000.0);
      expect(order.isRefundPending, true);
      expect(order.paymentStatus, PaymentStatus.refundPending);
    });

    test('5. Cancelled order with approved ₹800 unrecoverable lens cost reflects actual loss of ₹800', () {
      final order = OrderModel(
        id: 'ord_case_5',
        shopId: 'shop_1',
        invoiceNumber: 'INV-2026-005',
        customerId: 'cust_5',
        customerName: 'Karan Johar',
        customerPhone: '9876543214',
        paymentMethod: PaymentMethod.cash,
        totalCost: 5000.0,
        advancePaid: 1000.0,
        balanceDue: 0.0,
        items: [],
        grossSubtotal: 5000.0,
        taxAmount: 0.0,
        netTotal: 5000.0,
        paidAmount: 1000.0,
        refundedAmount: 1000.0,
        remainingAmount: 0.0,
        paymentStatus: PaymentStatus.refunded,
        deliveryStatus: DeliveryStatus.cancelled,
        status: OrderStatus.cancelled,
        losses: [
          OrderLossModel(
            lossId: 'loss_1',
            category: 'custom_lens',
            amount: 800.0,
            description: 'Custom high-index lenses already edged and unreturnable',
            approvalStatus: 'approved',
            approvedBy: 'owner_1',
            recordedBy: 'owner_1',
            recordedAt: DateTime.now(),
          ),
        ],
      );

      final totalApprovedLoss = order.losses
          .where((l) => l.isApproved && !l.isReversed)
          .fold(0.0, (sum, l) => sum + l.amount);

      expect(totalApprovedLoss, 800.0);
      expect(totalApprovedLoss < order.netTotal, true); // NOT the full ₹5,000 order value
    });

    test('6. Customer archival preserves legally required financial history', () {
      final customer = CustomerModel(
        id: 'cust_archive_test',
        shopId: 'shop_1',
        name: 'Gaurav Khanna',
        phone: '9876500000',
        whatsApp: '9876500000',
        totalSpent: 12500.0,
        totalOrdersCount: 3,
        isArchived: true,
        archivedAt: DateTime.now(),
        archivedBy: 'owner_1',
      );

      expect(customer.isArchived, true);
      expect(customer.totalSpent, 12500.0); // Financial history preserved
      expect(customer.totalOrdersCount, 3);
      expect(customer.archivedBy, 'owner_1');
    });
  });
}
