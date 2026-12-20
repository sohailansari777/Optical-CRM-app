import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { Order } from '../../src/modules/orders/order.model.js';
import { Customer } from '../../src/modules/customers/customer.model.js';
import { setMockTokenVerifier } from '../../src/config/firebase-admin.js';

describe('Simple POS Bill Feature Integration Tests', () => {
  let app;
  let authToken;
  let shop;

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
      if (token === 'pos_billing_token') {
        return {
          uid: 'fb_pos_owner_789',
          email: 'optical.pos@example.com',
          emailVerified: true,
          name: 'Sohail Khan',
        };
      }
      throw new Error('Invalid token');
    });

    const authRes = await request(app)
      .post('/api/v1/auth/firebase')
      .send({ idToken: 'pos_billing_token' });

    authToken = authRes.body.data.accessToken;
    shop = await Shop.findById(authRes.body.data.shop.id || authRes.body.data.shop._id);
  });

  it('1. Mandatory-field validation: rejects missing Customer Name', async () => {
    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: '',
        totalCost: 1500,
      });

    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('CUSTOMER_REQUIRED');
  });

  it('2. Mandatory-field validation: rejects missing or invalid Total Cost', async () => {
    // Missing totalCost
    const res1 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: 'Aarav Sharma',
      });
    expect(res1.status).toBe(400);

    // Negative totalCost
    const res2 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: 'Aarav Sharma',
        totalCost: -500,
      });
    expect(res2.status).toBe(400);
    expect(res2.body.error.code).toBe('INVALID_TOTAL_COST');

    // Zero totalCost
    const res3 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: 'Aarav Sharma',
        totalCost: 0,
      });
    expect(res3.status).toBe(400);
    expect(res3.body.error.code).toBe('INVALID_TOTAL_COST');
  });

  it('3. Optional fields left empty: successfully creates bill with only Customer Name and Total Cost', async () => {
    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: 'Pooja Verma',
        totalCost: 2200,
        // phone, frame, lens, advance left blank/empty
      });

    expect(res.status).toBe(201);
    const order = res.body.data.order;
    expect(order.customerName).toBe('Pooja Verma');
    expect(order.customerPhone).toBe('');
    expect(order.frameName).toBe('');
    expect(order.lensName).toBe('');
    expect(order.totalCost).toBe(2200);
    expect(order.advancePaid).toBe(0); // default 0
    expect(order.balanceDue).toBe(2200); // 2200 - 0
    expect(order.paymentStatus).toBe('unpaid');
    expect(order.tax).toBe(0); // No automatic tax
    expect(order.discount).toBe(0); // No automatic discount
    expect(order.orderDate).toBeDefined();

    // Verify customer automatically created in DB
    const cust = await Customer.findOne({ shopId: shop._id, name: 'Pooja Verma' });
    expect(cust).not.toBeNull();
    expect(cust.totalSpent).toBe(2200);
  });

  it('4. Zero advance: creates bill with ₹0 advance, full balance due, unpaid status', async () => {
    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: 'Kunal Deshmukh',
        customerPhone: '9820098200',
        frameName: 'Ray-Ban Matte Black',
        lensName: 'Blue Cut 1.56',
        totalCost: 4500,
        advancePaid: 0,
      });

    expect(res.status).toBe(201);
    const order = res.body.data.order;
    expect(order.customerPhone).toBe('9820098200');
    expect(order.frameName).toBe('Ray-Ban Matte Black');
    expect(order.lensName).toBe('Blue Cut 1.56');
    expect(order.totalCost).toBe(4500);
    expect(order.advancePaid).toBe(0);
    expect(order.balanceDue).toBe(4500);
    expect(order.paymentStatus).toBe('unpaid');
  });

  it('5. Partial advance: creates bill with partial advance, correct balance due, partial status', async () => {
    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: 'Neha Kapoor',
        customerPhone: '9876501234',
        frameName: 'Titan Elegance',
        lensName: 'Anti-Glare 1.50',
        totalCost: 3500,
        advancePaid: 1500,
      });

    expect(res.status).toBe(201);
    const order = res.body.data.order;
    expect(order.totalCost).toBe(3500);
    expect(order.advancePaid).toBe(1500);
    expect(order.balanceDue).toBe(2000); // 3500 - 1500
    expect(order.paymentStatus).toBe('partial');
  });

  it('6. Full payment: creates bill with full advance, ₹0 balance due, paid status', async () => {
    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: 'Vikram Mehta',
        customerPhone: '9123456780',
        totalCost: 5000,
        advancePaid: 5000,
      });

    expect(res.status).toBe(201);
    const order = res.body.data.order;
    expect(order.totalCost).toBe(5000);
    expect(order.advancePaid).toBe(5000);
    expect(order.balanceDue).toBe(0);
    expect(order.paymentStatus).toBe('paid');
  });

  it('7. Invalid advance amounts: rejects negative advance and advance exceeding total cost', async () => {
    // Negative advance
    const res1 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: 'Sameer Joshi',
        totalCost: 2000,
        advancePaid: -100,
      });
    expect(res1.status).toBe(400);
    expect(res1.body.error.code).toBe('INVALID_ADVANCE_PAID');

    // Advance exceeding total cost
    const res2 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: 'Sameer Joshi',
        totalCost: 2000,
        advancePaid: 2500,
      });
    expect(res2.status).toBe(400);
    expect(res2.body.error.code).toBe('ADVANCE_EXCEEDS_TOTAL');
  });

  it('8. Duplicate bill submissions: prevents duplicate invoice numbers', async () => {
    const res1 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: 'Anil Ambani',
        totalCost: 3000,
        invoiceNumber: 'INV-2026-DUP01',
      });
    expect(res1.status).toBe(201);

    const res2 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: 'Mukesh Ambani',
        totalCost: 4000,
        invoiceNumber: 'INV-2026-DUP01',
      });
    expect(res2.status).toBe(409);
    expect(res2.body.error.code).toBe('DUPLICATE_INVOICE');
  });

  it('9. Persistence after restart & historical retention: original creation date, total, advance, balance remain fixed', async () => {
    const historicalTime = new Date('2026-05-15T10:30:00.000Z');
    const savedOrder = await Order.create({
      shopId: shop._id,
      invoiceNumber: 'INV-2026-HIST01',
      customerName: 'Historical Customer',
      customerPhone: '9988776655',
      frameName: 'Classic Vintage',
      lensName: 'Bifocal 1.50',
      totalCost: 6000,
      advancePaid: 2000,
      balanceDue: 4000,
      subtotal: 6000,
      total: 6000,
      paidAmount: 2000,
      remainingAmount: 4000,
      paymentStatus: 'partial',
      paymentMethod: 'cash',
      orderDate: historicalTime,
    });

    // Reopen bill via GET /api/v1/sales/:id
    const fetchRes = await request(app)
      .get(`/api/v1/sales/${savedOrder._id}`)
      .set('Authorization', `Bearer ${authToken}`);

    expect(fetchRes.status).toBe(200);
    const fetched = fetchRes.body.data.order;
    expect(fetched.invoiceNumber).toBe('INV-2026-HIST01');
    expect(fetched.customerName).toBe('Historical Customer');
    expect(fetched.customerPhone).toBe('9988776655');
    expect(fetched.frameName).toBe('Classic Vintage');
    expect(fetched.lensName).toBe('Bifocal 1.50');
    expect(fetched.totalCost).toBe(6000);
    expect(fetched.advancePaid).toBe(2000);
    expect(fetched.balanceDue).toBe(4000);
    expect(new Date(fetched.orderDate).getTime()).toBe(historicalTime.getTime());
  });
});
