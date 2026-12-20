import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { Order } from '../../src/modules/orders/order.model.js';
import { Customer } from '../../src/modules/customers/customer.model.js';
import { Frame } from '../../src/modules/inventory/frame.model.js';
import { User } from '../../src/modules/users/user.model.js';
import { AuditLog } from '../../src/modules/audit/audit-log.model.js';
import { setMockTokenVerifier } from '../../src/config/firebase-admin.js';

describe('Optical Shop Revenue, Advance Payments, Cancellation, Refunds & Customer History Tests', () => {
  let app;
  let ownerToken;
  let staffToken;
  let shop;
  let testFrame;

  beforeAll(async () => {
    await connectTestDatabase();
    app = createApp();
  });

  afterAll(async () => {
    setMockTokenVerifier(null);
    await closeTestDatabase();
  });

  beforeEach(async () => {
    await clearTestDatabase();
    setMockTokenVerifier(null);

    setMockTokenVerifier((token) => {
      if (token === 'owner_token') {
        return {
          uid: 'owner_firebase_123',
          email: 'owner@opticalshop.com',
          emailVerified: true,
          name: 'Shop Owner',
        };
      }
      if (token === 'staff_token') {
        return {
          uid: 'staff_firebase_456',
          email: 'staff@opticalshop.com',
          emailVerified: true,
          name: 'Staff Member',
        };
      }
      throw new Error('Invalid token');
    });

    // 1. Authenticate Owner
    const ownerAuth = await request(app)
      .post('/api/v1/auth/firebase')
      .send({ idToken: 'owner_token' });

    ownerToken = ownerAuth.body.data.accessToken;
    shop = await Shop.findById(ownerAuth.body.data.shop.id || ownerAuth.body.data.shop._id);

    // 2. Create and authenticate Staff user under the same shop
    await User.create({
      shopId: shop._id,
      name: 'Staff Member',
      email: 'staff@opticalshop.com',
      role: 'staff',
      firebaseUid: 'staff_firebase_456',
    });

    const staffAuth = await request(app)
      .post('/api/v1/auth/firebase')
      .send({ idToken: 'staff_token' });
    staffToken = staffAuth.body.data.accessToken;

    // 3. Create sample test frame
    testFrame = await Frame.create({
      shopId: shop._id,
      name: 'Titanium Aviator',
      sku: 'TIT-AV-01',
      brand: 'Ray-Ban',
      sellingPrice: 5000,
      purchasePrice: 2000,
      stockQuantity: 10,
    });
  });

  // TEST 1: ₹5,000 order with ₹1,000 advance: collected payments ₹1,000, balance ₹4,000, sale not completed
  it('1. ₹5,000 order with ₹1,000 advance: collected payments ₹1,000, balance ₹4,000, sale not completed', async () => {
    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Aarav Sharma',
        customerPhone: '9876543210',
        totalCost: 5000,
        advancePaid: 1000,
        paymentMethod: 'cash',
      });

    expect(res.status).toBe(201);
    const order = res.body.data.order;
    expect(order.totalCost).toBe(5000);
    expect(order.advancePaid).toBe(1000);
    expect(order.paidAmount).toBe(1000);
    expect(order.balanceDue).toBe(4000);
    expect(order.remainingAmount).toBe(4000);
    expect(order.paymentStatus).toBe('partial');
    expect(order.payments.length).toBe(1);
    expect(order.payments[0].type).toBe('advance');
    expect(order.payments[0].amount).toBe(1000);

    // Verify dashboard: Collected is ₹1,000, Outstanding is ₹4,000, Completed Sales is ₹0 (sale not completed)
    const dashRes = await request(app)
      .get('/api/v1/dashboard/metrics')
      .set('Authorization', `Bearer ${ownerToken}`);

    expect(dashRes.status).toBe(200);
    const m = dashRes.body.data.metrics;
    expect(m.paymentsReceived).toBe(1000);
    expect(m.amountCollected).toBe(1000);
    expect(m.outstandingBalance).toBe(4000);
    expect(m.completedSales).toBe(0);
    expect(m.completedOrdersCount).toBe(0);
  });

  // TEST 2: Customer pays remaining ₹4,000 and collects product: total payments ₹5,000, balance zero, completed sale counted exactly once
  it('2. Customer pays remaining ₹4,000 and collects product: total payments ₹5,000, balance zero, completed sale counted exactly once', async () => {
    // Create initial sale: ₹5,000 with ₹1,000 advance
    const saleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Aarav Sharma',
        customerPhone: '9876543210',
        totalCost: 5000,
        advancePaid: 1000,
        paymentMethod: 'cash',
      });

    const orderId = saleRes.body.data.order.id || saleRes.body.data.order._id;

    // Collect remaining ₹4,000
    const payRes = await request(app)
      .post(`/api/v1/sales/${orderId}/payments`)
      .set('Authorization', `Bearer ${staffToken}`)
      .send({
        amount: 4000,
        paymentMethod: 'upi',
        notes: 'Final balance payment via UPI',
      });

    expect(payRes.status).toBe(200);
    const updatedOrder = payRes.body.data.order;
    expect(updatedOrder.paidAmount).toBe(5000);
    expect(updatedOrder.remainingAmount).toBe(0);
    expect(updatedOrder.balanceDue).toBe(0);
    expect(updatedOrder.paymentStatus).toBe('paid');
    expect(updatedOrder.payments.length).toBe(2);
    expect(updatedOrder.payments[0].amount).toBe(1000);
    expect(updatedOrder.payments[1].amount).toBe(4000);

    // Customer collects product -> handover / delivery
    const deliveryRes = await request(app)
      .patch(`/api/v1/sales/${orderId}/delivery`)
      .set('Authorization', `Bearer ${staffToken}`)
      .send({
        deliveryStatus: 'delivered',
        notes: 'Customer collected spectacles at counter',
      });

    expect(deliveryRes.status).toBe(200);
    expect(deliveryRes.body.data.order.deliveryStatus).toBe('delivered');
    expect(deliveryRes.body.data.order.status).toBe('delivered');

    // Verify dashboard: Completed Sales = ₹5,000 counted exactly once, Collections = ₹5,000, Outstanding = ₹0
    const dashRes = await request(app)
      .get('/api/v1/dashboard/metrics')
      .set('Authorization', `Bearer ${ownerToken}`);

    expect(dashRes.status).toBe(200);
    const m = dashRes.body.data.metrics;
    expect(m.paymentsReceived).toBe(5000);
    expect(m.amountCollected).toBe(5000);
    expect(m.outstandingBalance).toBe(0);
    expect(m.netCashCollections).toBe(5000);
    expect(m.completedSales).toBe(5000);
    expect(m.completedOrdersCount).toBe(1);
  });

  // TEST 3: Customer cancels after paying ₹1,000 and receives a full ₹1,000 refund: net cash collected ₹0, order cancelled, completed sales excluded, original payment and refund history preserved
  it('3. Customer cancels after paying ₹1,000 and receives a full ₹1,000 refund: net cash collected ₹0, order cancelled, completed sales excluded, original payment and refund history preserved', async () => {
    const saleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Rohan Mehra',
        totalCost: 5000,
        advancePaid: 1000,
      });

    const orderId = saleRes.body.data.order.id || saleRes.body.data.order._id;

    // Cancel order with immediate full ₹1,000 refund
    const cancelRes = await request(app)
      .post(`/api/v1/sales/${orderId}/cancel`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        reason: 'Customer cancelled order before lens edging',
        refundAmount: 1000,
        refundMethod: 'cash',
      });

    expect(cancelRes.status).toBe(200);
    const cancelled = cancelRes.body.data.order;
    expect(cancelled.status).toBe('cancelled');
    expect(cancelled.paymentStatus).toBe('refunded');
    expect(cancelled.refundedAmount).toBe(1000);
    expect(cancelled.cancellation.refundAmount).toBe(1000);

    // Verify transaction history preserves original advance and refund
    expect(cancelled.payments.length).toBeGreaterThanOrEqual(2);
    expect(cancelled.payments.some((p) => p.type === 'advance' && p.amount === 1000)).toBe(true);
    expect(cancelled.payments.some((p) => p.type === 'refund' && p.amount === 1000)).toBe(true);

    // Verify Dashboard metrics: Net cash collected is ₹0, completed sales excluded, cancelled order reported
    const dashRes = await request(app)
      .get('/api/v1/dashboard/metrics')
      .set('Authorization', `Bearer ${ownerToken}`);

    const m = dashRes.body.data.metrics;
    expect(m.paymentsReceived).toBe(1000);
    expect(m.refundsPaid).toBe(1000);
    expect(m.netCashCollections).toBe(0); // 1000 - 1000 = 0
    expect(m.completedSales).toBe(0);
    expect(m.outstandingBalance).toBe(0);
    expect(m.cancelledOrders.count).toBe(1);
    expect(m.cancelledOrders.totalAmount).toBe(5000);
  });

  // TEST 4: Customer cancels after paying ₹1,000 but refund is pending: refund is not counted as already paid; pending refund is shown separately
  it('4. Customer cancels after paying ₹1,000 but refund is pending: refund is not counted as already paid; pending refund is shown separately', async () => {
    const saleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Priya Patel',
        totalCost: 5000,
        advancePaid: 1000,
      });

    const orderId = saleRes.body.data.order.id || saleRes.body.data.order._id;

    // Cancel order with refund marked pending (e.g. awaiting owner bank transfer approval)
    const cancelRes = await request(app)
      .post(`/api/v1/sales/${orderId}/cancel`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        reason: 'Customer requested bank transfer refund, approval pending',
        refundAmount: 1000,
        refundPending: true,
      });

    expect(cancelRes.status).toBe(200);
    const cancelled = cancelRes.body.data.order;
    expect(cancelled.status).toBe('cancelled');
    expect(cancelled.paymentStatus).toBe('refund_pending');
    expect(cancelled.pendingRefundAmount).toBe(1000);
    expect(cancelled.refundedAmount).toBe(0); // Not paid yet!

    // Verify Dashboard: Refund is NOT counted as paid; net cash collected is STILL ₹1,000; pending refund shown separately
    const dashRes = await request(app)
      .get('/api/v1/dashboard/metrics')
      .set('Authorization', `Bearer ${ownerToken}`);

    const m = dashRes.body.data.metrics;
    expect(m.paymentsReceived).toBe(1000);
    expect(m.refundsPaid).toBe(0); // NOT counted as already paid!
    expect(m.netCashCollections).toBe(1000); // Intact until money is actually paid
    expect(m.refundsPending).toBe(1000); // Shown separately
    expect(m.completedSales).toBe(0);

    // Later: Process the pending refund via /refunds endpoint
    const refundRes = await request(app)
      .post(`/api/v1/sales/${orderId}/refunds`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        amount: 1000,
        reason: 'Bank transfer processed to customer',
        paymentMethod: 'bank_transfer',
      });

    expect(refundRes.status).toBe(200);
    expect(refundRes.body.data.order.paymentStatus).toBe('refunded');
    expect(refundRes.body.data.order.refundedAmount).toBe(1000);
    expect(refundRes.body.data.order.pendingRefundAmount).toBe(0);

    // Dashboard after paying refund: now refundsPaid = ₹1,000 and netCashCollections = ₹0
    const dashAfter = await request(app)
      .get('/api/v1/dashboard/metrics')
      .set('Authorization', `Bearer ${ownerToken}`);

    expect(dashAfter.body.data.metrics.refundsPaid).toBe(1000);
    expect(dashAfter.body.data.metrics.netCashCollections).toBe(0);
    expect(dashAfter.body.data.metrics.refundsPending).toBe(0);
  });

  // TEST 5: Cancelled order with an approved, documented ₹800 unrecoverable cost: actual loss reflects ₹800, not the full order value
  it('5. Cancelled order with an approved, documented ₹800 unrecoverable cost: actual loss reflects ₹800, not the full order value', async () => {
    const saleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Vikram Joshi',
        totalCost: 5000,
        advancePaid: 1000,
      });

    const orderId = saleRes.body.data.order.id || saleRes.body.data.order._id;

    // Cancel order with documented unrecoverable cost: custom lens lab expense of ₹800
    const cancelRes = await request(app)
      .post(`/api/v1/sales/${orderId}/cancel`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        reason: 'Customer cancelled after special custom lens was edged by lab',
        refundAmount: 1000,
        incurredCost: 800,
        lossCategory: 'Custom Lens Lab Charge',
        lossDescription: 'Non-reusable high index lens edged for frame',
      });

    expect(cancelRes.status).toBe(200);
    const order = cancelRes.body.data.order;
    expect(order.cancellation.actualLoss).toBe(800);
    expect(order.losses.length).toBe(1);
    expect(order.losses[0].amount).toBe(800);
    expect(order.losses[0].approvalStatus).toBe('approved');

    // Dashboard and reports reflect ₹800 actual loss, not ₹5,000 full order value
    const dashRes = await request(app)
      .get('/api/v1/dashboard/metrics')
      .set('Authorization', `Bearer ${ownerToken}`);

    const m = dashRes.body.data.metrics;
    expect(m.actualLoss).toBe(800); // Exactly ₹800, NOT ₹5,000!

    // Verify cancellation loss report
    const repRes = await request(app)
      .get('/api/v1/sales/reports/cancellation-loss')
      .set('Authorization', `Bearer ${ownerToken}`);

    expect(repRes.body.data.report.totalActualLoss).toBe(800);
  });

  // TEST 6: Cancelled order with no verified cost: actual loss remains ₹0
  it('6. Cancelled order with no verified cost: actual loss remains ₹0', async () => {
    const saleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Sanjay Kumar',
        totalCost: 5000,
        advancePaid: 0,
      });

    const orderId = saleRes.body.data.order.id || saleRes.body.data.order._id;

    // Cancel before any work or costs incurred
    const cancelRes = await request(app)
      .post(`/api/v1/sales/${orderId}/cancel`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        reason: 'Customer cancelled immediately before ordering',
        incurredCost: 0,
        refundAmount: 0,
      });

    expect(cancelRes.status).toBe(200);
    expect(cancelRes.body.data.order.cancellation.actualLoss).toBe(0);

    const dashRes = await request(app)
      .get('/api/v1/dashboard/metrics')
      .set('Authorization', `Bearer ${ownerToken}`);

    expect(dashRes.body.data.metrics.actualLoss).toBe(0);
  });

  // TEST 7: A refund or payment request submitted twice does not duplicate the transaction
  it('7. A refund or payment request submitted twice does not duplicate the transaction (idempotency)', async () => {
    const saleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Idempotent Test User',
        totalCost: 6000,
        advancePaid: 1000,
      });

    const orderId = saleRes.body.data.order.id || saleRes.body.data.order._id;
    const paymentKey = 'PAY_KEY_IDEMPOTENT_TEST_999';

    // 1. Payment idempotency
    const pay1 = await request(app)
      .post(`/api/v1/sales/${orderId}/payments`)
      .set('Authorization', `Bearer ${staffToken}`)
      .send({ amount: 2000, idempotencyKey: paymentKey });

    expect(pay1.status).toBe(200);
    expect(pay1.body.data.order.paidAmount).toBe(3000);

    const pay2 = await request(app)
      .post(`/api/v1/sales/${orderId}/payments`)
      .set('Authorization', `Bearer ${staffToken}`)
      .send({ amount: 2000, idempotencyKey: paymentKey });

    expect(pay2.status).toBe(200);
    expect(pay2.body.data.order.paidAmount).toBe(3000); // Did not add another 2000!

    // 2. Refund idempotency
    const refundKey = 'REF_KEY_IDEMPOTENT_TEST_888';
    const ref1 = await request(app)
      .post(`/api/v1/sales/${orderId}/refunds`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ amount: 500, reason: 'Test partial refund', idempotencyKey: refundKey });

    expect(ref1.status).toBe(200);
    expect(ref1.body.data.order.refundedAmount).toBe(500);

    const ref2 = await request(app)
      .post(`/api/v1/sales/${orderId}/refunds`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ amount: 500, reason: 'Test partial refund duplicate', idempotencyKey: refundKey });

    expect(ref2.status).toBe(200);
    expect(ref2.body.data.order.refundedAmount).toBe(500); // Did not double refund!
  });

  // TEST 8: An unauthorized user cannot cancel an order, issue a refund, or approve a loss
  it('8. An unauthorized user cannot cancel an order, issue a refund, or approve a loss', async () => {
    const saleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Security Authorization Check',
        totalCost: 3000,
        advancePaid: 1000,
      });

    const orderId = saleRes.body.data.order.id || saleRes.body.data.order._id;

    // Staff attempts to cancel order -> 403 Forbidden
    const cancelAttempt = await request(app)
      .post(`/api/v1/sales/${orderId}/cancel`)
      .set('Authorization', `Bearer ${staffToken}`)
      .send({ reason: 'Unauthorized staff cancellation attempt' });

    expect(cancelAttempt.status).toBe(403);
    expect(cancelAttempt.body.error.code).toBe('INSUFFICIENT_PERMISSIONS');

    // Staff attempts to issue refund -> 403 Forbidden
    const refundAttempt = await request(app)
      .post(`/api/v1/sales/${orderId}/refunds`)
      .set('Authorization', `Bearer ${staffToken}`)
      .send({ amount: 500 });

    expect(refundAttempt.status).toBe(403);
    expect(refundAttempt.body.error.code).toBe('INSUFFICIENT_PERMISSIONS');

    // Staff attempts to record/approve a loss -> 403 Forbidden
    const lossAttempt = await request(app)
      .post(`/api/v1/sales/${orderId}/losses`)
      .set('Authorization', `Bearer ${staffToken}`)
      .send({ amount: 400, description: 'Staff loss attempt' });

    expect(lossAttempt.status).toBe(403);
    expect(lossAttempt.body.error.code).toBe('INSUFFICIENT_PERMISSIONS');
  });

  // TEST 9: Editing or cancelling an order does not erase previous financial transactions
  it('9. Editing or cancelling an order does not erase previous financial transactions', async () => {
    // Create order with ₹1,000 advance
    const saleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'History Preservation Customer',
        totalCost: 5000,
        advancePaid: 1000,
      });

    const orderId = saleRes.body.data.order.id || saleRes.body.data.order._id;

    // Record second payment of ₹1,500
    await request(app)
      .post(`/api/v1/sales/${orderId}/payments`)
      .set('Authorization', `Bearer ${staffToken}`)
      .send({ amount: 1500, notes: 'Second installment' });

    // Customer cancels; owner refunds ₹1,500
    const cancelRes = await request(app)
      .post(`/api/v1/sales/${orderId}/cancel`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        reason: 'Customer cancelled mid-order',
        refundAmount: 1500,
      });

    expect(cancelRes.status).toBe(200);

    // Fetch order directly from DB to verify historical append-only integrity
    const savedOrder = await Order.findById(orderId);
    expect(savedOrder).not.toBeNull();
    expect(savedOrder.payments.length).toBeGreaterThanOrEqual(3);

    const advanceTxn = savedOrder.payments.find((p) => p.type === 'advance');
    const paymentTxn = savedOrder.payments.find((p) => p.type === 'payment');
    const refundTxn = savedOrder.payments.find((p) => p.type === 'refund');

    expect(advanceTxn).toBeDefined();
    expect(advanceTxn.amount).toBe(1000);

    expect(paymentTxn).toBeDefined();
    expect(paymentTxn.amount).toBe(1500);

    expect(refundTxn).toBeDefined();
    expect(refundTxn.amount).toBe(1500);
  });

  // TEST 10: A customer with multiple orders retains the other orders and required financial history when one order is cancelled
  it('10. A customer with multiple orders retains the other orders and required financial history when one order is cancelled', async () => {
    // 1. Create customer
    const custRes = await request(app)
      .post('/api/v1/customers')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        name: 'Multi Order Customer',
        phone: '9988776655',
      });

    const custId = custRes.body.data.customer.id || custRes.body.data.customer._id;

    // 2. Create Order 1 (₹4,000, fully paid, completed)
    const order1Res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerId: custId,
        customerName: 'Multi Order Customer',
        totalCost: 4000,
        advancePaid: 4000,
      });
    const order1Id = order1Res.body.data.order.id || order1Res.body.data.order._id;

    // Deliver Order 1
    await request(app)
      .patch(`/api/v1/sales/${order1Id}/delivery`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ deliveryStatus: 'delivered' });

    // 3. Create Order 2 (₹6,000, ₹2,000 advance)
    const order2Res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerId: custId,
        customerName: 'Multi Order Customer',
        totalCost: 6000,
        advancePaid: 2000,
      });
    const order2Id = order2Res.body.data.order.id || order2Res.body.data.order._id;

    // 4. Cancel Order 2 with ₹2,000 refund
    const cancelRes = await request(app)
      .post(`/api/v1/sales/${order2Id}/cancel`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        reason: 'Customer cancelled second order',
        refundAmount: 2000,
      });

    expect(cancelRes.status).toBe(200);

    // 5. Verify customer profile still exists and was NOT deleted
    const custCheck = await Customer.findById(custId);
    expect(custCheck).not.toBeNull();
    expect(custCheck.name).toBe('Multi Order Customer');

    // 6. Verify Order 1 is completely intact with its payment history and delivery status
    const order1Check = await Order.findById(order1Id);
    expect(order1Check).not.toBeNull();
    expect(order1Check.status).toBe('delivered');
    expect(order1Check.totalCost).toBe(4000);
    expect(order1Check.paidAmount).toBe(4000);
    expect(order1Check.payments.length).toBeGreaterThanOrEqual(1);

    // 7. Verify Order 2 is preserved as cancelled with financial history intact
    const order2Check = await Order.findById(order2Id);
    expect(order2Check).not.toBeNull();
    expect(order2Check.status).toBe('cancelled');
    expect(order2Check.refundedAmount).toBe(2000);

    // Dashboard metrics check:
    // Order 1 is a completed sale (₹4,000), Order 2 is cancelled (₹6,000).
    // Total cash collected = 4000 + 2000 = 6000; total refunds = 2000; net cash collections = 4000.
    const dashRes = await request(app)
      .get('/api/v1/dashboard/metrics')
      .set('Authorization', `Bearer ${ownerToken}`);

    const m = dashRes.body.data.metrics;
    expect(m.completedSales).toBe(4000);
    expect(m.netCashCollections).toBe(4000);
    expect(m.cancelledOrders.count).toBe(1);
    expect(m.cancelledOrders.totalAmount).toBe(6000);
  });

  // TEST 11: Inventory is adjusted only according to the actual return/restock outcome
  it('11. Inventory is adjusted only according to the actual return/restock outcome', async () => {
    // Initial stock is 10
    expect(testFrame.stockQuantity).toBe(10);

    // Create sale with frame item
    const saleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Frame Buyer',
        totalCost: 5000,
        advancePaid: 2000,
        items: [
          {
            title: testFrame.name,
            category: 'Frame',
            price: 5000,
            quantity: 2,
            productId: testFrame._id,
          },
        ],
      });

    // Stock should be decremented by 2 -> 8
    const frameAfterSale = await Frame.findById(testFrame._id);
    expect(frameAfterSale.stockQuantity).toBe(8);

    const orderId = saleRes.body.data.order.id || saleRes.body.data.order._id;

    // Cancel WITHOUT restock (e.g. customized or damaged item)
    await request(app)
      .post(`/api/v1/sales/${orderId}/cancel`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        reason: 'Customer cancelled but frame lenses cut/damaged, non-returnable',
        refundAmount: 1000,
        restockInventory: false,
      });

    // Stock should still be 8
    const frameNoRestock = await Frame.findById(testFrame._id);
    expect(frameNoRestock.stockQuantity).toBe(8);

    // Create a second sale
    const sale2 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Returnable Buyer',
        totalCost: 5000,
        advancePaid: 2000,
        items: [
          {
            title: testFrame.name,
            category: 'Frame',
            price: 5000,
            quantity: 3,
            productId: testFrame._id,
          },
        ],
      });

    // Stock decremented by 3 -> 5
    const frameAfterSale2 = await Frame.findById(testFrame._id);
    expect(frameAfterSale2.stockQuantity).toBe(5);

    const order2Id = sale2.body.data.order.id || sale2.body.data.order._id;

    // Cancel WITH restock (product returned in brand-new sellable condition)
    await request(app)
      .post(`/api/v1/sales/${order2Id}/cancel`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        reason: 'Uncut frame returned to stock in original box',
        refundAmount: 2000,
        restockInventory: true,
      });

    // Stock restored by 3 -> 8
    const frameRestocked = await Frame.findById(testFrame._id);
    expect(frameRestocked.stockQuantity).toBe(8);
  });
});
