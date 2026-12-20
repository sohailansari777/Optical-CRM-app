import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { Customer } from '../../src/modules/customers/customer.model.js';
import { Order } from '../../src/modules/orders/order.model.js';
import { Frame } from '../../src/modules/inventory/frame.model.js';
import { setMockTokenVerifier } from '../../src/config/firebase-admin.js';

describe('OptiManager New Sale / POS Prescription & Customer Synchronization Flow', () => {
  let app;
  let shop;
  let authToken;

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
      if (token === 'pos_sync_token') {
        return {
          uid: 'fb_pos_sync_owner',
          email: 'pos.sync@optimanager.test',
          emailVerified: true,
          name: 'Optical Owner',
        };
      }
      throw new Error('Invalid token');
    });

    const authRes = await request(app)
      .post('/api/v1/auth/firebase')
      .send({ idToken: 'pos_sync_token' });

    authToken = authRes.body.data.accessToken;
    shop = await Shop.findById(authRes.body.data.shop.id || authRes.body.data.shop._id);
  });

  it('1. Create new customer via POS, enter prescription values, complete sale, verify MongoDB persistence', async () => {
    const salePayload = {
      customerName: 'Aarav Patel',
      customerPhone: '9876543210',
      totalCost: 3500,
      advancePaid: 1000,
      paymentMethod: 'cash',
      prescription: {
        rightEye: {
          sph: '+1.25',
          cyl: '-0.75',
          vision: '6/6',
          add: '+1.50',
          pd: '63',
        },
        leftEye: {
          sph: '-2.00',
          cyl: '-0.50',
          vision: '6/7',
          add: '+1.50',
          pd: '63',
        },
        doctorName: 'Dr. Mehta',
      },
      frameName: 'Ray-Ban Wayfarer',
      lensName: 'Crizal Alize 1.56',
    };

    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send(salePayload);

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data.order).toBeDefined();
    expect(res.body.data.customer).toBeDefined();

    const orderId = res.body.data.order._id || res.body.data.order.id;
    const customerId = res.body.data.customer._id || res.body.data.customer.id;

    // Verify order in MongoDB
    const savedOrder = await Order.findById(orderId);
    expect(savedOrder).not.toBeNull();
    expect(savedOrder.customerName).toBe('Aarav Patel');
    expect(savedOrder.customerPhone).toBe('9876543210');
    expect(savedOrder.totalCost).toBe(3500);
    expect(savedOrder.advancePaid).toBe(1000);
    expect(savedOrder.balanceDue).toBe(2500);
    expect(savedOrder.paymentStatus).toBe('partial');
    expect(savedOrder.prescription).toBeDefined();
    expect(savedOrder.prescription.sphRight).toBe('+1.25');
    expect(savedOrder.prescription.cylRight).toBe('-0.75');
    expect(savedOrder.prescription.visionRight).toBe('6/6');
    expect(savedOrder.prescription.addRight).toBe('+1.50');
    expect(savedOrder.prescription.sphLeft).toBe('-2.00');
    expect(savedOrder.prescription.cylLeft).toBe('-0.50');
    expect(savedOrder.prescription.visionLeft).toBe('6/7');
    expect(savedOrder.prescription.addLeft).toBe('+1.50');
    expect(savedOrder.prescription.doctorName).toBe('Dr. Mehta');
    expect(savedOrder.prescription.orderInvoiceNumber).toBe(savedOrder.invoiceNumber);

    // Verify customer in MongoDB
    const savedCustomer = await Customer.findById(customerId);
    expect(savedCustomer).not.toBeNull();
    expect(savedCustomer.name).toBe('Aarav Patel');
    expect(savedCustomer.phone).toBe('9876543210');
    expect(savedCustomer.totalSpent).toBe(3500);
    expect(savedCustomer.totalOrdersCount).toBe(1);
    expect(savedCustomer.prescription).toBeDefined();
    expect(savedCustomer.prescription.sphRight).toBe('+1.25');
    expect(savedCustomer.prescription.sphLeft).toBe('-2.00');
    expect(savedCustomer.prescription.orderInvoiceNumber).toBe(savedOrder.invoiceNumber);

    // Verify Customer appears in Customer List API
    const listRes = await request(app)
      .get('/api/v1/customers')
      .set('Authorization', `Bearer ${authToken}`);
    expect(listRes.status).toBe(200);
    expect(listRes.body.data.customers).toHaveLength(1);
    expect(listRes.body.data.customers[0].name).toBe('Aarav Patel');
    expect(listRes.body.data.customers[0].outstandingBalance).toBe(2500);

    // Verify Customer Details API returns purchase and prescription history
    const detailRes = await request(app)
      .get(`/api/v1/customers/${customerId}`)
      .set('Authorization', `Bearer ${authToken}`);
    expect(detailRes.status).toBe(200);
    expect(detailRes.body.data.customer.name).toBe('Aarav Patel');
    expect(detailRes.body.data.orders).toHaveLength(1);
    expect(detailRes.body.data.orders[0].invoiceNumber).toBe(savedOrder.invoiceNumber);
    expect(detailRes.body.data.orders[0].prescription.sphRight).toBe('+1.25');
    expect(detailRes.body.data.orders[0].prescription.visionRight).toBe('6/6');
  });

  it('2. Select existing customer in POS, make second sale with updated prescription, verify history preservation & no duplicate customer', async () => {
    // 1. Initial sale creates customer with Rx 1
    const sale1 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: 'Meera Sen',
        customerPhone: '9123456789',
        totalCost: 2000,
        advancePaid: 2000,
        prescription: {
          rightEye: { sph: '+1.00', cyl: '0.00', vision: '6/6', add: '+1.00' },
          leftEye: { sph: '+1.00', cyl: '0.00', vision: '6/6', add: '+1.00' },
          doctorName: 'Dr. Rao',
        },
      });
    expect(sale1.status).toBe(201);
    const customerId = sale1.body.data.customer._id || sale1.body.data.customer.id;
    const inv1 = sale1.body.data.order.invoiceNumber;

    // 2. Second sale for same customer with updated Rx 2
    const sale2 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId,
        customerName: 'Meera Sen',
        customerPhone: '9123456789',
        totalCost: 4000,
        advancePaid: 1500,
        prescription: {
          rightEye: { sph: '+1.50', cyl: '-0.25', vision: '6/6', add: '+1.75' },
          leftEye: { sph: '+1.75', cyl: '-0.50', vision: '6/9', add: '+1.75' },
          doctorName: 'Dr. Sharma',
        },
      });
    expect(sale2.status).toBe(201);
    const inv2 = sale2.body.data.order.invoiceNumber;

    // Verify ONLY 1 customer exists in database (NO DUPLICATE)
    const allCustomers = await Customer.find({ shopId: shop._id });
    expect(allCustomers).toHaveLength(1);
    const customer = allCustomers[0];
    expect(customer._id.toString()).toBe(customerId.toString());
    expect(customer.totalSpent).toBe(6000);
    expect(customer.totalOrdersCount).toBe(2);

    // Latest prescription is on file
    expect(customer.prescription.sphRight).toBe('+1.50');
    expect(customer.prescription.sphLeft).toBe('+1.75');
    expect(customer.prescription.orderInvoiceNumber).toBe(inv2);

    // Earlier prescription is preserved in prescriptionHistory
    expect(customer.prescriptionHistory).toHaveLength(1);
    expect(customer.prescriptionHistory[0].sphRight).toBe('+1.00');
    expect(customer.prescriptionHistory[0].orderInvoiceNumber).toBe(inv1);

    // Both orders appear in Customer Details
    const detailRes = await request(app)
      .get(`/api/v1/customers/${customerId}`)
      .set('Authorization', `Bearer ${authToken}`);
    expect(detailRes.status).toBe(200);
    expect(detailRes.body.data.orders).toHaveLength(2);
    expect(detailRes.body.data.stats.totalPurchases).toBe(6000);
    expect(detailRes.body.data.stats.outstandingBalance).toBe(2500); // 4000 - 1500
  });

  it('3. Make a sale without prescription values, verify customer existing prescription is retained and not wiped', async () => {
    // 1. Initial sale with prescription
    const sale1 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerName: 'Sunil Gavaskar',
        customerPhone: '9888877777',
        totalCost: 1500,
        prescription: {
          rightEye: { sph: '+2.50', vision: '6/6' },
          leftEye: { sph: '+2.50', vision: '6/6' },
        },
      });
    expect(sale1.status).toBe(201);
    const customerId = sale1.body.data.customer._id || sale1.body.data.customer.id;

    // 2. Second sale with NO prescription (empty fields or blank)
    const sale2 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send({
        customerId,
        customerName: 'Sunil Gavaskar',
        totalCost: 800,
        prescription: {
          rightEye: { sph: '', cyl: '', vision: '', add: '' },
          leftEye: { sph: '', cyl: '', vision: '', add: '' },
        },
      });
    expect(sale2.status).toBe(201);

    // Customer existing prescription should still be +2.50, not blanked out
    const updatedCust = await Customer.findById(customerId);
    expect(updatedCust.prescription).not.toBeNull();
    expect(updatedCust.prescription.sphRight).toBe('+2.50');
    expect(updatedCust.prescriptionHistory).toHaveLength(0);
  });

  it('4. Idempotency & double-submission prevention: prevents double deduction of inventory on repeated submit', async () => {
    // Create frame with initial stock of 10
    const frame = await Frame.create({
      shopId: shop._id,
      brand: 'Titan',
      name: 'Titan Titanium 2026',
      sku: 'TT-2026-BLK',
      purchasePrice: 3000,
      sellingPrice: 5000,
      stockQuantity: 10,
    });

    const idempotencyKey = 'pos_key_test_unique_123';
    const salePayload = {
      customerName: 'Rajesh Khanna',
      totalCost: 5000,
      advancePaid: 5000,
      idempotencyKey,
      items: [
        {
          title: 'Titan Titanium 2026',
          category: 'Frame',
          price: 5000,
          quantity: 2,
          productId: frame._id,
        },
      ],
    };

    // First submission
    const res1 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send(salePayload);
    expect(res1.status).toBe(201);

    // Stock should be 10 - 2 = 8
    const frameAfter1 = await Frame.findById(frame._id);
    expect(frameAfter1.stockQuantity).toBe(8);

    // Second submission with same idempotencyKey (e.g. double-click retry)
    const res2 = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${authToken}`)
      .send(salePayload);
    expect(res2.status).toBe(200);
    expect(res2.body.data.message).toContain('idempotent submission');
    expect(res2.body.data.order._id.toString()).toBe(res1.body.data.order._id.toString());

    // Stock must STILL be 8, NOT deducted twice to 6
    const frameAfter2 = await Frame.findById(frame._id);
    expect(frameAfter2.stockQuantity).toBe(8);
  });
});
