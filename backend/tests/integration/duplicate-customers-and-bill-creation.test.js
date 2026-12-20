import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { Customer } from '../../src/modules/customers/customer.model.js';
import { Order } from '../../src/modules/orders/order.model.js';
import { Frame } from '../../src/modules/inventory/frame.model.js';
import { setMockTokenVerifier } from '../../src/config/firebase-admin.js';

describe('Duplicate Customer Validation and Bill Creation Integration Tests', () => {
  let app;
  let authToken;
  let shop;
  let shopId;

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
      if (token === 'valid_shop_owner_token') {
        return {
          uid: 'fb_owner_101',
          email: 'owner@opticaltest.com',
          emailVerified: true,
          name: 'Shop Owner',
        };
      }
      throw new Error('Invalid token');
    });

    const authRes = await request(app)
      .post('/api/v1/auth/firebase')
      .send({ idToken: 'valid_shop_owner_token' });

    authToken = authRes.body.data.accessToken;
    shop = await Shop.findById(authRes.body.data.shop.id || authRes.body.data.shop._id);
    shopId = shop._id;
  });

  // TEST 1: Create two customers with the same name and different mobile numbers
  it('1. Allows creating multiple customers with the same name but different mobile numbers', async () => {
    const cust1 = await request(app)
      .post('/api/v1/customers')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        name: 'Rahul Sharma',
        phone: '9876543210',
        city: 'Mumbai',
      });

    expect(cust1.status).toBe(201);
    expect(cust1.body.success).toBe(true);
    expect(cust1.body.data.customer.name).toBe('Rahul Sharma');
    expect(cust1.body.data.customer.phone).toBe('9876543210');

    const cust2 = await request(app)
      .post('/api/v1/customers')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        name: 'Rahul Sharma',
        phone: '9811122233',
        city: 'Delhi',
      });

    expect(cust2.status).toBe(201);
    expect(cust2.body.success).toBe(true);
    expect(cust2.body.data.customer.name).toBe('Rahul Sharma');
    expect(cust2.body.data.customer.phone).toBe('9811122233');

    // Verify both records exist with distinct IDs in MongoDB
    const records = await Customer.find({ shopId, name: 'Rahul Sharma' });
    expect(records.length).toBe(2);
    expect(records[0]._id.toString()).not.toBe(records[1]._id.toString());
  });

  // TEST 2: Registering same normalized mobile number in same shop twice identifies existing customer
  it('2. Safely identifies existing customer when attempting to register duplicate mobile in same shop', async () => {
    const cust1 = await request(app)
      .post('/api/v1/customers')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        name: 'Priya Patel',
        phone: '+91 98200 12345',
      });
    expect(cust1.status).toBe(201);

    // Try creating duplicate with different formatting but same normalized digits
    const dupRes = await request(app)
      .post('/api/v1/customers')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        name: 'Priya P.',
        phone: '9820012345',
      });

    expect(dupRes.status).toBe(409);
    expect(dupRes.body.success).toBe(false);
    expect(dupRes.body.error.code).toBe('DUPLICATE_CUSTOMER_PHONE');
    expect(dupRes.body.error.details.existingCustomer).toBeDefined();
    expect(dupRes.body.error.details.existingCustomer.name).toBe('Priya Patel');

    // Also verify two customers with same name and no mobile number CAN both be saved
    const walkin1 = await request(app)
      .post('/api/v1/customers')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        name: 'Walk-in Guest',
        phone: '',
      });
    expect(walkin1.status).toBe(201);

    const walkin2 = await request(app)
      .post('/api/v1/customers')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        name: 'Walk-in Guest',
        phone: '',
      });
    expect(walkin2.status).toBe(201);

    const walkins = await Customer.find({ shopId, name: 'Walk-in Guest' });
    expect(walkins.length).toBe(2);
  });

  // TEST 3: Create a valid bill from POS and verify saved in MongoDB
  it('3. Successfully creates a valid POS bill and persists order, stock decrement, and customer in MongoDB', async () => {
    // 1. Create product frame in inventory with 10 units
    const frame = await Frame.create({
      shopId,
      name: 'Titan Titanium Rimless',
      sku: 'TIT-RIM-01',
      brand: 'Titan',
      sellingPrice: 2400,
      purchasePrice: 1200,
      stockQuantity: 10,
    });

    const posPayload = {
      customerName: 'Vikram Malhotra',
      customerPhone: '9845098450',
      customerAddress: '42 MG Road, Bangalore',
      frameName: 'Titan Titanium Rimless',
      lensName: 'Blue Cut Single Vision',
      totalCost: 3500,
      advancePaid: 1500,
      balanceDue: 2000,
      discount: 0,
      paymentMethod: 'upi',
      idempotencyKey: 'pos_test_key_001',
      prescription: {
        sphRight: '-1.50',
        cylRight: '-0.50',
        axisRight: '90',
        visionRight: '6/6',
        sphLeft: '-1.75',
        cylLeft: '-0.25',
        axisLeft: '180',
        visionLeft: '6/6',
        pd: '64',
        doctorName: 'Dr. S. K. Mehta',
      },
    };

    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send(posPayload);

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data.order).toBeDefined();
    expect(res.body.data.order.invoiceNumber).toMatch(/^INV-/);
    expect(res.body.data.order.totalCost).toBe(3500);
    expect(res.body.data.order.advancePaid).toBe(1500);
    expect(res.body.data.order.balanceDue).toBe(2000);

    // Verify order in MongoDB
    const savedOrder = await Order.findOne({ shopId, invoiceNumber: res.body.data.order.invoiceNumber });
    expect(savedOrder).not.toBeNull();
    expect(savedOrder.customerName).toBe('Vikram Malhotra');
    expect(savedOrder.customerPhone).toBe('9845098450');

    // Verify frame stock decremented from 10 to 9
    const updatedFrame = await Frame.findById(frame._id);
    expect(updatedFrame.stockQuantity).toBe(9);

    // Verify customer record created and metrics updated
    const customer = await Customer.findById(savedOrder.customerId);
    expect(customer).not.toBeNull();
    expect(customer.name).toBe('Vikram Malhotra');
    expect(customer.totalSpent).toBe(3500);
    expect(customer.totalOrdersCount).toBe(1);
    expect(customer.prescription.sphRight).toBe('-1.50');
  });

  // TEST 4: Open saved bill again and verify customer, products, totals, and prescription
  it('4. Retrieves the saved bill and verifies all customer, items, totals, and prescription details', async () => {
    const posPayload = {
      customerName: 'Ananya Deshmukh',
      customerPhone: '9765432100',
      customerAddress: '15 FC Road, Pune',
      frameName: 'Ray-Ban Wayfarer',
      lensName: 'Crizal Progressive',
      totalCost: 5000,
      advancePaid: 5000,
      balanceDue: 0,
      paymentMethod: 'card',
      prescription: {
        sphRight: '+2.00',
        cylRight: '-0.75',
        visionRight: '6/9',
        addRight: '+1.50',
        sphLeft: '+2.25',
        cylLeft: '-0.50',
        visionLeft: '6/9',
        addLeft: '+1.50',
        pd: '63',
      },
    };

    const createRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send(posPayload);

    const orderId = createRes.body.data.order._id || createRes.body.data.order.id;

    // Fetch the bill
    const getRes = await request(app)
      .get(`/api/v1/sales/${orderId}`)
      .set('Authorization', `Bearer ${authToken}`);

    expect(getRes.status).toBe(200);
    expect(getRes.body.success).toBe(true);

    const order = getRes.body.data.order;
    expect(order.customerName).toBe('Ananya Deshmukh');
    expect(order.customerPhone).toBe('9765432100');
    expect(order.customerAddress).toBe('15 FC Road, Pune');
    expect(order.totalCost).toBe(5000);
    expect(order.advancePaid).toBe(5000);
    expect(order.balanceDue).toBe(0);
    expect(order.paymentStatus).toBe('paid');
    expect(order.prescription).toBeDefined();
    expect(order.prescription.sphRight).toBe('+2.00');
    expect(order.prescription.addRight).toBe('+1.50');
    expect(order.items.length).toBeGreaterThanOrEqual(1);
  });

  // TEST 5: Failed bill submission shows no false success and does not deduct inventory
  it('5. Rejects invalid bill submission without false success and does not deduct inventory', async () => {
    const frame = await Frame.create({
      shopId,
      name: 'Oakley Sport Frame',
      sku: 'OAK-001',
      brand: 'Oakley',
      sellingPrice: 4000,
      purchasePrice: 2000,
      stockQuantity: 2,
    });

    // 1. Missing Customer Name -> Expect 400
    const failRes1 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: '',
        frameName: 'Oakley Sport Frame',
        totalCost: 4000,
      });

    expect(failRes1.status).toBe(400);
    expect(failRes1.body.success).toBe(false);

    // 2. Advance exceeds Total Cost -> Expect 400
    const failRes2 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: 'Test Customer',
        frameName: 'Oakley Sport Frame',
        totalCost: 4000,
        advancePaid: 5000,
      });

    expect(failRes2.status).toBe(400);
    expect(failRes2.body.error.code).toBe('ADVANCE_EXCEEDS_TOTAL');

    // 3. Verify frame stock was NOT deducted (remains 2)
    const intactFrame = await Frame.findById(frame._id);
    expect(intactFrame.stockQuantity).toBe(2);

    // 4. Verify no order was created in DB
    const orderCount = await Order.countDocuments({ shopId });
    expect(orderCount).toBe(0);
  });

  // TEST 6: Retry a bill request with idempotency key prevents duplicate sale and double stock deduction
  it('6. Idempotent retry prevents duplicate order creation and prevents double stock deduction', async () => {
    const frame = await Frame.create({
      shopId,
      name: 'Gucci Aviator',
      sku: 'GUC-AVI-01',
      brand: 'Gucci',
      sellingPrice: 8000,
      purchasePrice: 4000,
      stockQuantity: 5,
    });

    const idempotencyKey = 'retry_test_key_999';
    const saleData = {
      customerName: 'Sameer Sen',
      customerPhone: '9988776655',
      frameName: 'Gucci Aviator',
      totalCost: 8000,
      advancePaid: 8000,
      idempotencyKey,
    };

    // First submission
    const res1 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send(saleData);

    expect(res1.status).toBe(201);
    const invoiceNumber = res1.body.data.order.invoiceNumber;

    // Verify stock decremented by 1 (5 -> 4)
    let frameAfterFirst = await Frame.findById(frame._id);
    expect(frameAfterFirst.stockQuantity).toBe(4);

    // Second submission with SAME idempotency key (simulating retry or double-click)
    const res2 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send(saleData);

    expect(res2.status).toBe(200);
    expect(res2.body.data.order.invoiceNumber).toBe(invoiceNumber);

    // Verify EXACTLY 1 order exists in database
    const orders = await Order.find({ shopId });
    expect(orders.length).toBe(1);

    // Verify stock was NOT decremented again (remains 4, not 3)
    let frameAfterSecond = await Frame.findById(frame._id);
    expect(frameAfterSecond.stockQuantity).toBe(4);
  });
});
