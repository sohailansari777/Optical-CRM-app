import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { Order } from '../../src/modules/orders/order.model.js';
import { Customer } from '../../src/modules/customers/customer.model.js';
import { User } from '../../src/modules/users/user.model.js';
import { setMockTokenVerifier } from '../../src/config/firebase-admin.js';

describe('Customer Automatic Record Maintenance & Order Linkage Tests', () => {
  let app;
  let ownerToken;
  let shop;
  let otherShopOwnerToken;
  let otherShop;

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
          name: 'Primary Owner',
        };
      }
      if (token === 'other_owner_token') {
        return {
          uid: 'other_owner_firebase_789',
          email: 'other_owner@opticalshop.com',
          emailVerified: true,
          name: 'Other Shop Owner',
        };
      }
      throw new Error('Invalid token');
    });

    // 1. Authenticate Shop 1 Owner
    const ownerAuth = await request(app)
      .post('/api/v1/auth/firebase')
      .send({ idToken: 'owner_token' });
    ownerToken = ownerAuth.body.data.accessToken;
    shop = await Shop.findById(ownerAuth.body.data.shop.id || ownerAuth.body.data.shop._id);

    // 2. Authenticate Shop 2 Owner for data isolation tests
    const otherAuth = await request(app)
      .post('/api/v1/auth/firebase')
      .send({ idToken: 'other_owner_token' });
    otherShopOwnerToken = otherAuth.body.data.accessToken;
    otherShop = await Shop.findById(otherAuth.body.data.shop.id || otherAuth.body.data.shop._id);
  });

  it('1. Automatically creates customer on first sale and normalizes phone number', async () => {
    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Rajesh Khanna',
        customerPhone: '+91 98765-43210',
        totalCost: 3500,
        advancePaid: 1000,
        prescription: {
          sphRight: '-1.25',
          cylRight: '-0.50',
          axisRight: '90',
          pd: '63',
          doctorName: 'Dr. Sen',
        },
      });

    expect(res.status).toBe(201);
    const order = res.body.data.order;
    expect(order.customerPhone).toBe('9876543210');
    expect(order.prescription).toBeDefined();
    expect(order.prescription.sphRight).toBe('-1.25');

    // Customer created in DB with normalized phone and prescription
    const customer = await Customer.findOne({ shopId: shop._id, phone: '9876543210' });
    expect(customer).not.toBeNull();
    expect(customer.name).toBe('Rajesh Khanna');
    expect(customer.prescription.sphRight).toBe('-1.25');
    expect(customer.totalSpent).toBe(3500);
    expect(customer.totalOrdersCount).toBe(1);
    expect(order.customerId.toString()).toBe(customer._id.toString());
  });

  it('2. Reuses existing customer on repeat purchase with different phone formatting (no duplicate created)', async () => {
    // First purchase with "+91 9876543210"
    const sale1 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Priya Patel',
        customerPhone: '+91 98765 43210',
        totalCost: 4000,
        advancePaid: 2000,
      });
    expect(sale1.status).toBe(201);

    const initialCustomersCount = await Customer.countDocuments({ shopId: shop._id });
    expect(initialCustomersCount).toBe(1);

    // Second purchase with "09876543210" (different format, same customer)
    const sale2 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Priya Patel',
        customerPhone: '09876543210',
        totalCost: 2500,
        advancePaid: 2500,
      });
    expect(sale2.status).toBe(201);

    // Verify still exactly 1 customer record exists in DB (no duplicates)
    const afterCustomersCount = await Customer.countDocuments({ shopId: shop._id });
    expect(afterCustomersCount).toBe(1);

    const customer = await Customer.findOne({ shopId: shop._id });
    expect(customer.totalSpent).toBe(6500); // 4000 + 2500
    expect(customer.totalOrdersCount).toBe(2);

    // Both orders point to the exact same customer ID
    expect(sale1.body.data.order.customerId.toString()).toBe(customer._id.toString());
    expect(sale2.body.data.order.customerId.toString()).toBe(customer._id.toString());
  });

  it('3. Calculates outstanding balance from actual active orders and tracks advance payment status', async () => {
    // Order 1: ₹5000 with ₹1000 advance -> balance ₹4000, partial payment
    const sale1 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Vikram Joshi',
        customerPhone: '9811122233',
        totalCost: 5000,
        advancePaid: 1000,
      });
    expect(sale1.status).toBe(201);
    expect(sale1.body.data.order.remainingAmount).toBe(4000);
    expect(sale1.body.data.order.paymentStatus).toBe('partial');

    // Order 2: ₹3000 with ₹0 advance -> balance ₹3000, unpaid
    const sale2 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Vikram Joshi',
        customerPhone: '9811122233',
        totalCost: 3000,
        advancePaid: 0,
      });
    expect(sale2.status).toBe(201);

    const customer = await Customer.findOne({ shopId: shop._id, phone: '9811122233' });

    // Fetch customer details via GET /api/v1/customers/:id
    const detailRes = await request(app)
      .get(`/api/v1/customers/${customer._id}`)
      .set('Authorization', `Bearer ${ownerToken}`);

    expect(detailRes.status).toBe(200);
    const { stats, orders, transactions } = detailRes.body.data;

    expect(stats.totalPurchases).toBe(8000); // 5000 + 3000
    expect(stats.totalCollected).toBe(1000); // 1000 advance
    expect(stats.outstandingBalance).toBe(7000); // 4000 + 3000
    expect(stats.totalOrders).toBe(2);
    expect(orders.length).toBe(2);
    expect(transactions.length).toBe(1); // One advance transaction recorded
    expect(transactions[0].amount).toBe(1000);
  });

  it('4. Retains customer and financial history when an order is cancelled with refund', async () => {
    const saleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Meera Rajput',
        customerPhone: '9833344455',
        totalCost: 6000,
        advancePaid: 2000,
      });
    expect(saleRes.status).toBe(201);
    const orderId = saleRes.body.data.order.id || saleRes.body.data.order._id;

    // Cancel order with ₹2000 refund
    const cancelRes = await request(app)
      .post(`/api/v1/sales/${orderId}/cancel`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        reason: 'Customer requested frame change / cancellation',
        refundAmount: 2000,
      });
    expect(cancelRes.status).toBe(200);

    // Verify Customer record is RETAINED
    const customer = await Customer.findOne({ shopId: shop._id, phone: '9833344455' });
    expect(customer).not.toBeNull();
    expect(customer.name).toBe('Meera Rajput');

    // Customer details endpoint reflects cancellation and refund
    const detailRes = await request(app)
      .get(`/api/v1/customers/${customer._id}`)
      .set('Authorization', `Bearer ${ownerToken}`);

    expect(detailRes.status).toBe(200);
    const { stats, orders, transactions } = detailRes.body.data;

    // Outstanding balance is 0 for cancelled order
    expect(stats.outstandingBalance).toBe(0);
    expect(stats.totalRefunded).toBe(2000);
    expect(stats.cancelledOrdersCount).toBe(1);
    expect(orders[0].status).toBe('cancelled');

    // Transactions retain both original advance payment and refund record
    const advanceTxn = transactions.find((t) => t.type === 'advance');
    const refundTxn = transactions.find((t) => t.type === 'refund');
    expect(advanceTxn).toBeDefined();
    expect(advanceTxn.amount).toBe(2000);
    expect(refundTxn).toBeDefined();
    expect(refundTxn.amount).toBe(2000);
  });

  it('5. Enforces shop-level data isolation across all customer queries', async () => {
    // Create customer in Shop 1
    const saleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Shop 1 Customer',
        customerPhone: '9999911111',
        totalCost: 1500,
      });
    expect(saleRes.status).toBe(201);
    const shop1Customer = await Customer.findOne({ shopId: shop._id, phone: '9999911111' });

    // Shop 2 Owner attempts to access Shop 1 Customer -> must be 404
    const getRes = await request(app)
      .get(`/api/v1/customers/${shop1Customer._id}`)
      .set('Authorization', `Bearer ${otherShopOwnerToken}`);
    expect(getRes.status).toBe(404);

    // Shop 2 Owner lists customers -> Shop 1 Customer must not appear
    const listRes = await request(app)
      .get('/api/v1/customers')
      .set('Authorization', `Bearer ${otherShopOwnerToken}`);
    expect(listRes.status).toBe(200);
    expect(listRes.body.data.customers.length).toBe(0);
  });

  it('6. Supports customer search by name, phone, and customer ID with date/status filters', async () => {
    const sale1 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        customerName: 'Ananya Roy',
        customerPhone: '9777788888',
        totalCost: 2000,
      });
    const cust1 = await Customer.findOne({ shopId: shop._id, phone: '9777788888' });

    // Search by name
    const searchName = await request(app)
      .get('/api/v1/customers?search=Ananya')
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(searchName.status).toBe(200);
    expect(searchName.body.data.customers.length).toBe(1);
    expect(searchName.body.data.customers[0].name).toBe('Ananya Roy');

    // Search by phone with spaces
    const searchPhone = await request(app)
      .get('/api/v1/customers?search=+91 97777 88888')
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(searchPhone.status).toBe(200);
    expect(searchPhone.body.data.customers.length).toBe(1);

    // Search by Customer ID
    const searchId = await request(app)
      .get(`/api/v1/customers?search=${cust1._id}`)
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(searchId.status).toBe(200);
    expect(searchId.body.data.customers.length).toBe(1);

    // Filter by order status confirmed
    const filterStatus = await request(app)
      .get('/api/v1/customers?orderStatus=confirmed')
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(filterStatus.status).toBe(200);
    expect(filterStatus.body.data.customers.length).toBe(1);

    // Filter by order status cancelled (should be 0)
    const filterCancelled = await request(app)
      .get('/api/v1/customers?orderStatus=cancelled')
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(filterCancelled.status).toBe(200);
    expect(filterCancelled.body.data.customers.length).toBe(0);
  });
});
