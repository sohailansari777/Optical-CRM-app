import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import mongoose from 'mongoose';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { Customer } from '../../src/modules/customers/customer.model.js';
import { Order } from '../../src/modules/orders/order.model.js';
import { setMockTokenVerifier } from '../../src/config/firebase-admin.js';

describe('10,000 Customer Scale & All Payment/Cancellation Scenarios Integration Tests', () => {
  let app;
  let ownerToken;
  let shop;

  const TOTAL_CUSTOMERS = 10000;
  const FULL_PAID_COUNT = 4000;
  const PARTIAL_PAID_COUNT = 3500;
  const CANCELLED_COUNT = 1500;
  const UNPAID_COUNT = 1000; // 4000 + 3500 + 1500 + 1000 = 10000

  let sampleFullCustomerId;
  let samplePartialCustomerId;
  let samplePartialOrderId;
  let sampleCancelledCustomerId;
  let sampleUnpaidCustomerId;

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
      if (token === 'scale_owner_token') {
        return {
          uid: 'scale_owner_uid_001',
          email: 'scale.owner@opticalshop.com',
          emailVerified: true,
          name: 'Scale Test Owner',
        };
      }
      throw new Error('Invalid token');
    });

    const authRes = await request(app)
      .post('/api/v1/auth/firebase')
      .send({ idToken: 'scale_owner_token' });

    ownerToken = authRes.body.data.accessToken;
    shop = await Shop.findById(authRes.body.data.shop.id || authRes.body.data.shop._id);

    const now = new Date();
    const customerDocs = new Array(TOTAL_CUSTOMERS);
    const orderDocs = new Array(TOTAL_CUSTOMERS);

    for (let i = 0; i < TOTAL_CUSTOMERS; i += 1) {
      const customerId = new mongoose.Types.ObjectId();
      const orderId = new mongoose.Types.ObjectId();
      const padded = String(i + 1).padStart(5, '0');
      const phone = String(9000000000 + i);
      const name = `Customer ${padded}`;

      let totalCost = 0;
      let paidAmount = 0;
      let remainingAmount = 0;
      let refundedAmount = 0;
      let paymentStatus = 'unpaid';
      let status = 'confirmed';
      let deliveryStatus = 'pending';
      let paymentMethod = 'cash';
      let totalSpent = 0;
      let cancellation;
      const payments = [];

      if (i < FULL_PAID_COUNT) {
        // Cohort 1: Full Paid & Delivered (4,000)
        totalCost = 3000;
        paidAmount = 3000;
        remainingAmount = 0;
        paymentStatus = 'paid';
        status = 'delivered';
        deliveryStatus = 'delivered';
        paymentMethod = 'upi';
        totalSpent = 3000;
        payments.push({
          transactionId: `TXN-10K-${padded}-1`,
          amount: 3000,
          date: now,
          paymentMethod: 'upi',
          type: 'payment',
          notes: 'Full upfront payment',
        });
        if (i === 0) sampleFullCustomerId = customerId.toString();
      } else if (i < FULL_PAID_COUNT + PARTIAL_PAID_COUNT) {
        // Cohort 2: Partially Paid (3,500)
        totalCost = 5000;
        paidAmount = 2000;
        remainingAmount = 3000;
        paymentStatus = 'partial';
        status = 'confirmed';
        deliveryStatus = 'in_lab';
        paymentMethod = 'cash';
        totalSpent = 5000;
        payments.push({
          transactionId: `TXN-10K-${padded}-1`,
          amount: 2000,
          date: now,
          paymentMethod: 'cash',
          type: 'advance',
          notes: 'Advance payment',
        });
        if (i === FULL_PAID_COUNT) {
          samplePartialCustomerId = customerId.toString();
          samplePartialOrderId = orderId.toString();
        }
      } else if (i < FULL_PAID_COUNT + PARTIAL_PAID_COUNT + CANCELLED_COUNT) {
        // Cohort 3: Cancelled Orders with Full Advance Refunded (1,500)
        totalCost = 4000;
        paidAmount = 1000;
        remainingAmount = 0;
        refundedAmount = 1000;
        paymentStatus = 'refunded';
        status = 'cancelled';
        deliveryStatus = 'cancelled';
        paymentMethod = 'cash';
        totalSpent = 0;
        cancellation = {
          cancelledAt: now,
          reason: 'Bulk 10k cancellation scenario',
          refundAmount: 1000,
          nonRefundableCharge: 0,
          actualLoss: 0,
          restocked: false,
        };
        payments.push(
          {
            transactionId: `TXN-10K-${padded}-1`,
            amount: 1000,
            date: now,
            paymentMethod: 'cash',
            type: 'advance',
          },
          {
            transactionId: `TXN-10K-${padded}-2`,
            amount: 1000,
            date: now,
            paymentMethod: 'cash',
            type: 'refund',
          },
        );
        if (i === FULL_PAID_COUNT + PARTIAL_PAID_COUNT) {
          sampleCancelledCustomerId = customerId.toString();
        }
      } else {
        // Cohort 4: Unpaid Orders (1,000)
        totalCost = 2500;
        paidAmount = 0;
        remainingAmount = 2500;
        paymentStatus = 'unpaid';
        status = 'confirmed';
        deliveryStatus = 'pending';
        paymentMethod = 'cash';
        totalSpent = 2500;
        if (i === TOTAL_CUSTOMERS - 1) {
          sampleUnpaidCustomerId = customerId.toString();
        }
      }

      customerDocs[i] = {
        _id: customerId,
        shopId: shop._id,
        name,
        phone,
        whatsappNumber: phone,
        email: `cust${padded}@example.com`,
        totalSpent,
        totalOrdersCount: 1,
        outstandingBalance: remainingAmount,
      };

      orderDocs[i] = {
        _id: orderId,
        shopId: shop._id,
        invoiceNumber: `INV-10K-${padded}`,
        customerId,
        customerName: name,
        customerPhone: phone,
        frameName: 'Titan Edge Frame',
        lensName: 'Blue Cut Lens',
        items: [
          {
            title: 'Titan Edge Frame',
            category: 'Frame',
            price: totalCost,
            quantity: 1,
          },
        ],
        subtotal: totalCost,
        discount: 0,
        tax: 0,
        total: totalCost,
        totalCost,
        advancePaid: paidAmount,
        balanceDue: remainingAmount,
        paidAmount,
        remainingAmount,
        refundedAmount,
        pendingRefundAmount: 0,
        paymentMethod,
        paymentStatus,
        status,
        deliveryStatus,
        orderDate: now,
        payments,
        ...(cancellation ? { cancellation } : {}),
      };
    }

    await Customer.insertMany(customerDocs, { ordered: true });
    await Order.insertMany(orderDocs, { ordered: true });
  }, 60000);

  it('1. Handles 10,000 customers & orders cleanly on /customers, /sales, search, pagination, and /dashboard/metrics', async () => {
    const dbCustomerCount = await Customer.countDocuments({ shopId: shop._id });
    const dbOrderCount = await Order.countDocuments({ shopId: shop._id });
    expect(dbCustomerCount).toBe(10000);
    expect(dbOrderCount).toBe(10000);

    // 1. Dashboard Metrics at 10,000-order scale
    const dashStart = Date.now();
    const dashRes = await request(app)
      .get('/api/v1/dashboard/metrics')
      .set('Authorization', `Bearer ${ownerToken}`);
    const dashMs = Date.now() - dashStart;

    expect(dashRes.status).toBe(200);
    expect(dashMs).toBeLessThan(10000);

    const m = dashRes.body.data.metrics;
    // Collected = 4000*3000 + 3500*2000 + 1500*1000 + 1000*0 = 20,500,000
    expect(m.paymentsReceived).toBe(20500000);
    expect(m.amountCollected).toBe(20500000);
    // Refunds = 1500*1000 = 1,500,000
    expect(m.refundsPaid).toBe(1500000);
    expect(m.netCashCollections).toBe(19000000);
    // Outstanding = 3500*3000 + 1000*2500 = 13,000,000
    expect(m.outstandingBalance).toBe(13000000);
    // Completed Sales = 4000*3000 = 12,000,000
    expect(m.completedSales).toBe(12000000);
    expect(m.completedOrdersCount).toBe(4000);
    // Cancelled = 1500 * 4000 = 6,000,000
    expect(m.cancelledOrders.count).toBe(1500);
    expect(m.cancelledOrders.totalAmount).toBe(6000000);

    // 2. Paginated Customer List & Full 10,000 Customer List with dynamic outstandingBalance aggregation
    const pagedCustRes = await request(app)
      .get('/api/v1/customers?page=2&limit=50')
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(pagedCustRes.status).toBe(200);
    expect(pagedCustRes.body.data.customers.length).toBe(50);

    const fullCustStart = Date.now();
    const fullCustRes = await request(app)
      .get('/api/v1/customers')
      .set('Authorization', `Bearer ${ownerToken}`);
    const fullCustMs = Date.now() - fullCustStart;

    expect(fullCustRes.status).toBe(200);
    expect(fullCustRes.body.data.customers.length).toBe(10000);
    expect(fullCustMs).toBeLessThan(10000);

    const custMap = new Map(
      fullCustRes.body.data.customers.map((c) => [c.id || c._id, c]),
    );
    expect(custMap.get(sampleFullCustomerId).outstandingBalance).toBe(0);
    expect(custMap.get(samplePartialCustomerId).outstandingBalance).toBe(3000);
    expect(custMap.get(sampleCancelledCustomerId).outstandingBalance).toBe(0);
    expect(custMap.get(sampleUnpaidCustomerId).outstandingBalance).toBe(2500);

    // 3. Search by phone & filter by orderStatus=cancelled across 10,000 customers
    const searchRes = await request(app)
      .get('/api/v1/customers?search=9000005555')
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(searchRes.status).toBe(200);
    expect(searchRes.body.data.customers.length).toBe(1);
    expect(searchRes.body.data.customers[0].phone).toBe('9000005555');

    const cancelledFilterRes = await request(app)
      .get('/api/v1/customers?orderStatus=cancelled')
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(cancelledFilterRes.status).toBe(200);
    expect(cancelledFilterRes.body.data.customers.length).toBe(1500);

    // 4. Paginated & Filtered /sales across 10,000 orders
    const pagedSalesRes = await request(app)
      .get('/api/v1/sales?page=1&limit=50')
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(pagedSalesRes.status).toBe(200);
    expect(pagedSalesRes.body.data.orders.length).toBe(50);

    const partialSalesRes = await request(app)
      .get('/api/v1/sales?paymentStatus=partial')
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(partialSalesRes.status).toBe(200);
    expect(partialSalesRes.body.data.orders.length).toBe(3500);
  }, 60000);

  it('2. Executes live Partial Paid -> Full Paid, Partial -> Cancelled (with refund & loss), Full Paid -> Cancelled (pending refund -> refunded), and concurrent sales on top of 10,000 records', async () => {
    // A. Partial Paid -> Pay remaining balance on an existing 10k-cohort partial order -> Full Paid -> Delivered
    const payExistingRes = await request(app)
      .post(`/api/v1/sales/${samplePartialOrderId}/payments`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        amount: 3000,
        paymentMethod: 'bank_transfer',
        notes: 'Settled remaining ₹3,000 under 10k dataset',
      });

    expect(payExistingRes.status).toBe(200);
    expect(payExistingRes.body.data.order.paidAmount).toBe(5000);
    expect(payExistingRes.body.data.order.remainingAmount).toBe(0);
    expect(payExistingRes.body.data.order.paymentStatus).toBe('paid');

    const deliverExistingRes = await request(app)
      .patch(`/api/v1/sales/${samplePartialOrderId}/delivery`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ deliveryStatus: 'delivered', notes: 'Handed over to customer' });

    expect(deliverExistingRes.status).toBe(200);
    expect(deliverExistingRes.body.data.order.status).toBe('delivered');

    const partialCustDetail = await request(app)
      .get(`/api/v1/customers/${samplePartialCustomerId}`)
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(partialCustDetail.status).toBe(200);
    expect(partialCustDetail.body.data.stats.outstandingBalance).toBe(0);
    expect(partialCustDetail.body.data.stats.totalCollected).toBe(5000);

    // B. New Customer #10001: Partial Paid (₹2,000 of ₹6,000) -> +₹1,000 installment -> Cancelled with ₹2,500 refund & ₹500 loss
    const partialSaleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Live Partial Cancelled Customer',
        customerPhone: '9888800001',
        frameName: 'Ray-Ban Clubmaster',
        lensName: 'Progressive 1.67',
        totalCost: 6000,
        advancePaid: 2000,
        paymentMethod: 'upi',
      });
    expect(partialSaleRes.status).toBe(201);
    const livePartialOrderId =
      partialSaleRes.body.data.order.id || partialSaleRes.body.data.order._id;
    const livePartialCustId = partialSaleRes.body.data.order.customerId;

    const secondPayRes = await request(app)
      .post(`/api/v1/sales/${livePartialOrderId}/payments`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        amount: 1000,
        paymentMethod: 'cash',
        notes: 'Second partial installment',
      });
    expect(secondPayRes.status).toBe(200);
    expect(secondPayRes.body.data.order.paidAmount).toBe(3000);
    expect(secondPayRes.body.data.order.remainingAmount).toBe(3000);
    expect(secondPayRes.body.data.order.paymentStatus).toBe('partial');

    const cancelPartialRes = await request(app)
      .post(`/api/v1/sales/${livePartialOrderId}/cancel`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        reason: 'Customer cancelled custom progressive order',
        refundAmount: 2500,
        refundMethod: 'upi',
        incurredCost: 500,
        lossCategory: 'Lab Processing',
        lossDescription: 'Progressive blank non-refundable fee',
      });
    expect(cancelPartialRes.status).toBe(200);
    expect(cancelPartialRes.body.data.order.status).toBe('cancelled');
    expect(cancelPartialRes.body.data.order.refundedAmount).toBe(2500);
    expect(cancelPartialRes.body.data.order.remainingAmount).toBe(0);
    expect(cancelPartialRes.body.data.order.cancellation.actualLoss).toBe(500);

    const cancelledCustDetail = await request(app)
      .get(`/api/v1/customers/${livePartialCustId}`)
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(cancelledCustDetail.status).toBe(200);
    expect(cancelledCustDetail.body.data.stats.outstandingBalance).toBe(0);
    expect(cancelledCustDetail.body.data.stats.cancelledOrdersCount).toBe(1);
    expect(cancelledCustDetail.body.data.transactions.length).toBeGreaterThanOrEqual(3);

    // C. New Customer #10002: Full Paid (₹4,000) -> Cancelled with Pending Refund -> Later Refunded
    const fullSaleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Live Full Cancelled Customer',
        customerPhone: '9888800002',
        frameName: 'Oakley Holbrook',
        lensName: 'Polarized Grey',
        totalCost: 4000,
        advancePaid: 4000,
        paymentMethod: 'card',
      });
    expect(fullSaleRes.status).toBe(201);
    expect(fullSaleRes.body.data.order.paymentStatus).toBe('paid');
    const liveFullOrderId =
      fullSaleRes.body.data.order.id || fullSaleRes.body.data.order._id;

    const cancelFullPendingRes = await request(app)
      .post(`/api/v1/sales/${liveFullOrderId}/cancel`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        reason: 'Frame temple defect noticed before delivery',
        refundAmount: 4000,
        refundPending: true,
      });
    expect(cancelFullPendingRes.status).toBe(200);
    expect(cancelFullPendingRes.body.data.order.paymentStatus).toBe('refund_pending');
    expect(cancelFullPendingRes.body.data.order.pendingRefundAmount).toBe(4000);
    expect(cancelFullPendingRes.body.data.order.refundedAmount).toBe(0);

    const settleRefundRes = await request(app)
      .post(`/api/v1/sales/${liveFullOrderId}/refunds`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        amount: 4000,
        reason: 'Full card/bank refund settled',
        paymentMethod: 'bank_transfer',
      });
    expect(settleRefundRes.status).toBe(200);
    expect(settleRefundRes.body.data.order.paymentStatus).toBe('refunded');
    expect(settleRefundRes.body.data.order.refundedAmount).toBe(4000);
    expect(settleRefundRes.body.data.order.pendingRefundAmount).toBe(0);

    // D. Burst of 5 concurrent full/partial POS sales with 10,000+ orders in DB -> zero invoiceNumber collisions
    const concurrentRequests = Array.from({ length: 5 }, (_, idx) =>
      request(app)
        .post('/api/v1/sales')
        .set('Authorization', `Bearer ${ownerToken}`)
        .send({
          customerName: `Burst Customer ${idx + 1}`,
          customerPhone: `988880010${idx}`,
          totalCost: 2000,
          advancePaid: idx % 2 === 0 ? 2000 : 1000,
          paymentMethod: 'upi',
        }),
    );
    const concurrentResponses = await Promise.all(concurrentRequests);
    for (const r of concurrentResponses) {
      expect(r.status).toBe(201);
    }
    const invoiceNumbers = new Set(
      concurrentResponses.map((r) => r.body.data.order.invoiceNumber),
    );
    expect(invoiceNumbers.size).toBe(5);

    // E. Final aggregate dashboard reconciliation across all 10,007 orders
    // Deltas on top of baseline:
    // + paymentsReceived: +3000 (Scenario A) +3000 (Scenario B) +4000 (Scenario C) +8000 (Burst: 3*2000 + 2*1000) = +18,000 => 20,518,000
    // + refundsPaid: +2500 (Scenario B) +4000 (Scenario C) = +6,500 => 1,506,500
    // + netCashCollections: 20,518,000 - 1,506,500 = 19,011,500
    // + outstandingBalance: -3000 (Scenario A) + 2*1000 (Burst partial) = -1,000 => 12,999,000
    // + completedSales: +5000 (Scenario A delivered) => 12,005,000 (4001 orders)
    // + cancelledOrders: +2 orders (+6000 +4000 = +10,000) => count 1502, totalAmount 6,010,000
    // + actualLoss: +500 (Scenario B) => 500
    const finalDashRes = await request(app)
      .get('/api/v1/dashboard/metrics')
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(finalDashRes.status).toBe(200);
    const fm = finalDashRes.body.data.metrics;
    expect(fm.paymentsReceived).toBe(20518000);
    expect(fm.refundsPaid).toBe(1506500);
    expect(fm.netCashCollections).toBe(19011500);
    expect(fm.outstandingBalance).toBe(12999000);
    expect(fm.completedSales).toBe(12005000);
    expect(fm.completedOrdersCount).toBe(4001);
    expect(fm.cancelledOrders.count).toBe(1502);
    expect(fm.cancelledOrders.totalAmount).toBe(6010000);
    expect(fm.actualLoss).toBe(500);
  }, 60000);
});
