import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { User } from '../../src/modules/users/user.model.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { Customer } from '../../src/modules/customers/customer.model.js';
import { Frame } from '../../src/modules/inventory/frame.model.js';
import { Order } from '../../src/modules/orders/order.model.js';
import { setMockTokenVerifier } from '../../src/config/firebase-admin.js';

describe('Real-Time Billing Calculations & Validation Scenarios', () => {
  let app;
  let authToken;
  let shop;
  let customer;
  let frameRayBan;
  let frameTitan;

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

    // Register shopkeeper
    setMockTokenVerifier((token) => {
      if (token === 'shopkeeper_billing_token') {
        return {
          uid: 'fb_billing_owner_101',
          email: 'optician.test@gmail.com',
          emailVerified: true,
          name: 'Optical Owner',
        };
      }
      throw new Error('Invalid token');
    });

    const authRes = await request(app)
      .post('/api/v1/auth/firebase')
      .send({ idToken: 'shopkeeper_billing_token' });

    authToken = authRes.body.data.accessToken;
    shop = await Shop.findById(authRes.body.data.shop.id || authRes.body.data.shop._id);

    // Create real test customer
    customer = await Customer.create({
      shopId: shop._id,
      name: 'Ramesh Gupta',
      phone: '9876543210',
      email: 'ramesh.gupta@example.com',
    });

    // Create real test inventory frames
    frameRayBan = await Frame.create({
      shopId: shop._id,
      name: 'Aviator Classic',
      brand: 'Ray-Ban',
      sku: 'RB-3025-001',
      category: 'Full Rim',
      purchasePrice: 2800,
      sellingPrice: 4500,
      stockQuantity: 10,
    });

    frameTitan = await Frame.create({
      shopId: shop._id,
      name: 'Titan Edge Slim',
      brand: 'Titan',
      sku: 'TT-EDG-002',
      category: 'Half Rim',
      purchasePrice: 1500,
      sellingPrice: 3000,
      stockQuantity: 2,
    });
  });

  // Scenario 1: Create a bill with no discount
  it('Scenario 1: should create a bill with default zero discount and authoritative server calculations', async () => {
    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId: customer._id.toString(),
        items: [
          {
            title: 'Ray-Ban Aviator Classic',
            category: 'Frame',
            price: 4500,
            quantity: 1,
            productId: frameRayBan._id.toString(),
          },
          {
            title: 'Single Vision Anti-Glare 1.50',
            category: 'Lens',
            price: 1200,
            quantity: 1,
          },
        ],
        // discount omitted -> must default to 0
      });

    expect(res.status).toBe(201);
    const order = res.body.data.order;
    expect(order.subtotal).toBe(5700); // 4500 + 1200
    expect(order.discount).toBe(0);
    // 18% GST on 5700: 5700 * 0.18 = 1026
    expect(order.tax).toBe(1026);
    expect(order.total).toBe(6726); // 5700 + 1026
    expect(order.orderDate).toBeDefined();

    // Check inventory decrement
    const updatedFrame = await Frame.findById(frameRayBan._id);
    expect(updatedFrame.stockQuantity).toBe(9);
  });

  // Scenario 2: Create a bill with a manually entered discount
  it('Scenario 2: should create a bill with a manually entered discount and calculate tax on discounted subtotal', async () => {
    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId: customer._id.toString(),
        items: [
          {
            title: 'Ray-Ban Aviator Classic',
            category: 'Frame',
            price: 4500,
            quantity: 1,
            productId: frameRayBan._id.toString(),
          },
        ],
        discount: 500, // Manually applied discount
        paidAmount: 4720,
      });

    expect(res.status).toBe(201);
    const order = res.body.data.order;
    expect(order.subtotal).toBe(4500);
    expect(order.discount).toBe(500);
    // Taxable = 4500 - 500 = 4000. 18% GST on 4000 = 720
    expect(order.tax).toBe(720);
    // Net total = 4000 + 720 = 4720
    expect(order.total).toBe(4720);
    expect(order.paidAmount).toBe(4720);
    expect(order.remainingAmount).toBe(0);
    expect(order.paymentStatus).toBe('paid');
  });

  // Scenario 3: Change product quantity and verify recalculated totals
  it('Scenario 3: should calculate line totals from product quantity changes', async () => {
    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId: customer._id.toString(),
        items: [
          {
            title: 'Titan Edge Slim',
            category: 'Frame',
            price: 3000,
            quantity: 2, // 2 frames purchased
            productId: frameTitan._id.toString(),
          },
        ],
        discount: 0,
      });

    expect(res.status).toBe(201);
    const order = res.body.data.order;
    // Subtotal = 3000 * 2 = 6000
    expect(order.subtotal).toBe(6000);
    // 18% GST on 6000 = 1080
    expect(order.tax).toBe(1080);
    expect(order.total).toBe(7080);

    // Frame stock decremented by 2 (2 - 2 = 0)
    const updatedFrame = await Frame.findById(frameTitan._id);
    expect(updatedFrame.stockQuantity).toBe(0);
  });

  // Scenario 4: Verify applicable tax is calculated correctly without duplication
  it('Scenario 4: should apply configured shop GST rate accurately without double taxation', async () => {
    // Subtotal: 1000. Taxable: 1000. Tax: 180. Total: 1180.
    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId: customer._id.toString(),
        items: [
          {
            title: 'Computer Glasses Anti-Glare',
            category: 'Lens',
            price: 1000,
            quantity: 1,
          },
        ],
        discount: 0,
      });

    expect(res.status).toBe(201);
    const order = res.body.data.order;
    expect(order.subtotal).toBe(1000);
    expect(order.tax).toBe(180);
    expect(order.total).toBe(1180); // Exact 18% GST, not duplicated
  });

  // Scenario 5: Create two bills at different times and verify their timestamps remain distinct
  it('Scenario 5: should create distinct authoritative timestamps for different bills', async () => {
    const res1 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId: customer._id.toString(),
        items: [{ title: 'Single Vision Lens', category: 'Lens', price: 1000, quantity: 1 }],
      });

    // Small delay to ensure separate milliseconds
    await new Promise((r) => setTimeout(r, 50));

    const res2 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId: customer._id.toString(),
        items: [{ title: 'Single Vision Lens', category: 'Lens', price: 1000, quantity: 1 }],
      });

    expect(res1.status).toBe(201);
    expect(res2.status).toBe(201);

    const time1 = new Date(res1.body.data.order.orderDate).getTime();
    const time2 = new Date(res2.body.data.order.orderDate).getTime();

    expect(time2).toBeGreaterThanOrEqual(time1);
    expect(res1.body.data.order.invoiceNumber).not.toBe(res2.body.data.order.invoiceNumber);
  });

  // Scenario 6: Reopen an old bill and confirm its original date, prices, and totals remain unchanged
  it('Scenario 6: reopening a historical bill preserves original timestamp, prices, and totals', async () => {
    const createRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId: customer._id.toString(),
        items: [
          {
            title: 'Ray-Ban Aviator Classic',
            category: 'Frame',
            price: 4500,
            quantity: 1,
            productId: frameRayBan._id.toString(),
          },
        ],
        discount: 200,
      });

    const savedOrder = createRes.body.data.order;
    const originalDate = savedOrder.orderDate;
    const originalTotal = savedOrder.total;
    const originalSubtotal = savedOrder.subtotal;

    // Simulate price change in inventory for Ray-Ban frame
    frameRayBan.sellingPrice = 6000;
    await frameRayBan.save();

    // Reopen / fetch historical bill by ID
    const fetchRes = await request(app)
      .get(`/api/v1/sales/${savedOrder.id || savedOrder._id}`)
      .set('Authorization', `Bearer ${authToken}`);

    expect(fetchRes.status).toBe(200);
    const retrievedOrder = fetchRes.body.data.order;

    // Historical bill must retain original snapshot, NOT recalculate with new 6000 frame price
    expect(retrievedOrder.orderDate).toBe(originalDate);
    expect(retrievedOrder.subtotal).toBe(originalSubtotal);
    expect(retrievedOrder.total).toBe(originalTotal);
    expect(retrievedOrder.items[0].price).toBe(4500);
  });

  // Scenario 7: Test empty inventory, insufficient stock, API failure, and duplicate submissions
  it('Scenario 7: rejects insufficient stock, negative quantities, discount exceeding subtotal, and duplicate invoices', async () => {
    // 7.1 Insufficient stock (frameTitan has only 2 in stock, request 5)
    const stockRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId: customer._id.toString(),
        items: [
          {
            title: 'Titan Edge Slim',
            category: 'Frame',
            price: 3000,
            quantity: 5,
            productId: frameTitan._id.toString(),
          },
        ],
      });

    expect(stockRes.status).toBe(400);
    expect(stockRes.body.error.code).toBe('INSUFFICIENT_STOCK');

    // 7.2 Negative quantity
    const negQtyRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId: customer._id.toString(),
        items: [
          {
            title: 'Ray-Ban Aviator',
            category: 'Frame',
            price: 4500,
            quantity: -2,
            productId: frameRayBan._id.toString(),
          },
        ],
      });

    expect(negQtyRes.status).toBe(400);
    expect(negQtyRes.body.error.code).toBe('INVALID_QUANTITY');

    // 7.3 Discount exceeding subtotal
    const discRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId: customer._id.toString(),
        items: [
          {
            title: 'Single Vision Anti-Glare',
            category: 'Lens',
            price: 1000,
            quantity: 1,
          },
        ],
        discount: 2500, // 2500 > 1000 subtotal
      });

    expect(discRes.status).toBe(400);
    expect(discRes.body.error.code).toBe('DISCOUNT_EXCEEDS_SUBTOTAL');

    // 7.4 Duplicate custom invoice
    const inv1 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId: customer._id.toString(),
        invoiceNumber: 'INV-CUSTOM-999',
        items: [{ title: 'Cleaning Cloth', category: 'Accessory', price: 100, quantity: 1 }],
      });
    expect(inv1.status).toBe(201);

    const inv2 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId: customer._id.toString(),
        invoiceNumber: 'INV-CUSTOM-999',
        items: [{ title: 'Cleaning Cloth', category: 'Accessory', price: 100, quantity: 1 }],
      });
    expect(inv2.status).toBe(409);
    expect(inv2.body.error.code).toBe('DUPLICATE_INVOICE');
  });

  // Scenario 8: Verify dashboard totals against real saved transactions
  it('Scenario 8: dashboard metrics calculate daily, weekly, monthly, yearly revenue from real transactions only', async () => {
    // Create 1 paid order of ₹1180
    await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId: customer._id.toString(),
        items: [{ title: 'Lens 1', category: 'Lens', price: 1000, quantity: 1 }],
        paidAmount: 1180,
      });

    // Create 1 partial order of ₹2360 with ₹1000 paid
    await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId: customer._id.toString(),
        items: [{ title: 'Lens 2', category: 'Lens', price: 2000, quantity: 1 }],
        paidAmount: 1000,
      });

    // Create 1 cancelled order (should NOT count in revenue)
    await Order.create({
      shopId: shop._id,
      invoiceNumber: 'INV-CANCELLED-001',
      customerId: customer._id,
      customerName: customer.name,
      customerPhone: customer.phone,
      items: [{ title: 'Cancelled Frame', category: 'Frame', price: 5000, quantity: 1 }],
      subtotal: 5000,
      tax: 900,
      total: 5900,
      paidAmount: 0,
      remainingAmount: 5900,
      status: 'cancelled',
      orderDate: new Date(),
    });

    const dashRes = await request(app)
      .get('/api/v1/dashboard/metrics')
      .set('Authorization', `Bearer ${authToken}`);

    expect(dashRes.status).toBe(200);
    const { metrics } = dashRes.body.data;

    // Total sales = 1180 + 2360 = 3540 (cancelled order excluded)
    expect(metrics.totalSales).toBe(3540);
    expect(metrics.todaySales).toBe(3540);
    expect(metrics.weeklySales).toBe(3540);
    expect(metrics.monthlySales).toBe(3540);
    expect(metrics.yearlySales).toBe(3540);
    // Pending payments = 2360 - 1000 = 1360
    expect(metrics.pendingPayments).toBe(1360);
    expect(metrics.totalOrders).toBe(2); // cancelled excluded
  });
});
