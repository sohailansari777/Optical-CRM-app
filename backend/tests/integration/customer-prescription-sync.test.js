import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { Customer } from '../../src/modules/customers/customer.model.js';
import { Order } from '../../src/modules/orders/order.model.js';
import { setMockTokenVerifier } from '../../src/config/firebase-admin.js';

describe('OptiManager Customer and Eye Prescription Data Synchronization Tests', () => {
  let app;
  let shopA;
  let shopB;
  let tokenA;
  let tokenB;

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
      if (token === 'token_shop_a') {
        return {
          uid: 'uid_shop_a',
          email: 'shopA@optimanager.test',
          emailVerified: true,
          name: 'Shop A Owner',
        };
      }
      if (token === 'token_shop_b') {
        return {
          uid: 'uid_shop_b',
          email: 'shopB@optimanager.test',
          emailVerified: true,
          name: 'Shop B Owner',
        };
      }
      throw new Error('Invalid token');
    });

    const resA = await request(app)
      .post('/api/v1/auth/firebase')
      .send({ idToken: 'token_shop_a' });
    tokenA = resA.body.data.accessToken;
    shopA = await Shop.findById(resA.body.data.shop.id || resA.body.data.shop._id);

    const resB = await request(app)
      .post('/api/v1/auth/firebase')
      .send({ idToken: 'token_shop_b' });
    tokenB = resB.body.data.accessToken;
    shopB = await Shop.findById(resB.body.data.shop.id || resB.body.data.shop._id);
  });

  it('1. Creates a customer in MongoDB and verifies it appears in the customer list and details', async () => {
    const custPayload = {
      name: 'Rohan Sharma',
      phone: '+91 98765 43210',
      email: 'rohan.sharma@example.com',
      address: '12 MG Road',
      city: 'Bengaluru',
      notes: 'Prefers anti-reflective coatings',
    };

    const res = await request(app)
      .post('/api/v1/customers')
      .set('Authorization', `Bearer ${tokenA}`)
      .send(custPayload);

    expect(res.status).toBe(201);
    expect(res.body.data.customer).toBeDefined();
    const customerId = res.body.data.customer._id || res.body.data.customer.id;
    expect(customerId).toBeDefined();
    expect(res.body.data.customer.name).toBe('Rohan Sharma');
    // Normalized phone format
    expect(res.body.data.customer.phone).toBe('9876543210');

    // Verify it appears in customer list
    const listRes = await request(app)
      .get('/api/v1/customers')
      .set('Authorization', `Bearer ${tokenA}`);
    expect(listRes.status).toBe(200);
    expect(listRes.body.data.customers).toHaveLength(1);
    expect(listRes.body.data.customers[0].name).toBe('Rohan Sharma');

    // Verify search by name, phone, and id
    const searchByName = await request(app)
      .get('/api/v1/customers?search=Rohan')
      .set('Authorization', `Bearer ${tokenA}`);
    expect(searchByName.body.data.customers).toHaveLength(1);

    const searchByPhone = await request(app)
      .get('/api/v1/customers?search=9876543210')
      .set('Authorization', `Bearer ${tokenA}`);
    expect(searchByPhone.body.data.customers).toHaveLength(1);

    // Verify details endpoint
    const detailsRes = await request(app)
      .get(`/api/v1/customers/${customerId}`)
      .set('Authorization', `Bearer ${tokenA}`);
    expect(detailsRes.status).toBe(200);
    expect(detailsRes.body.data.customer.email).toBe('rohan.sharma@example.com');
    expect(detailsRes.body.data.customer.city).toBe('Bengaluru');
  });

  it('2. Edits customer contact details and verifies the updated values persist everywhere', async () => {
    const cust = await Customer.create({
      shopId: shopA._id,
      name: 'Initial Name',
      phone: '9888877777',
      email: 'initial@test.com',
      address: 'Old Address',
      city: 'Old City',
    });

    const updatePayload = {
      name: 'Vikram Patel',
      phone: '9888877777',
      email: 'vikram.patel@test.com',
      address: '45 Residency Road',
      city: 'Pune',
      notes: 'VIP customer',
    };

    const updateRes = await request(app)
      .patch(`/api/v1/customers/${cust._id}`)
      .set('Authorization', `Bearer ${tokenA}`)
      .send(updatePayload);

    expect(updateRes.status).toBe(200);
    expect(updateRes.body.data.customer.name).toBe('Vikram Patel');
    expect(updateRes.body.data.customer.city).toBe('Pune');

    // Verify directly in MongoDB
    const persisted = await Customer.findById(cust._id);
    expect(persisted.name).toBe('Vikram Patel');
    expect(persisted.email).toBe('vikram.patel@test.com');
    expect(persisted.address).toBe('45 Residency Road');
    expect(persisted.city).toBe('Pune');
    expect(persisted.notes).toBe('VIP customer');
  });

  it('3. Reuses existing customer when the same normalized mobile number is provided during sale', async () => {
    const existing = await Customer.create({
      shopId: shopA._id,
      name: 'Ananya Roy',
      phone: '9123456789',
      email: 'ananya@test.com',
    });

    const saleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${tokenA}`)
      .send({
        customerName: 'Ananya Roy',
        customerPhone: '+91 (91234) 56789', // Different formatting of same phone
        totalCost: 2400,
        advancePaid: 2400,
        paymentMethod: 'cash',
      });

    expect(saleRes.status).toBe(201);
    expect(saleRes.body.data.order.customerId.toString()).toBe(existing._id.toString());

    // Verify no duplicate customer record was created in this shop
    const totalCustomers = await Customer.countDocuments({ shopId: shopA._id });
    expect(totalCustomers).toBe(1);

    // Verify customer metrics were updated on the existing customer
    const updatedCustomer = await Customer.findById(existing._id);
    expect(updatedCustomer.totalSpent).toBe(2400);
    expect(updatedCustomer.totalOrdersCount).toBe(1);
    expect(updatedCustomer.lastOrderDate).toBeDefined();
  });

  it('4. Saves eye prescription values (RE/LE: SPH, CYL, Vision, ADD) with an order, links order reference, and updates customer', async () => {
    const prescriptionData = {
      rightEye: {
        sph: '-1.50',
        cyl: '-0.50',
        axis: '90',
        add: '+2.00',
        vision: '6/6',
        pd: '64',
      },
      leftEye: {
        sph: '-1.25',
        cyl: '-0.75',
        axis: '85',
        add: '+2.00',
        vision: '6/7',
        pd: '64',
      },
      doctorName: 'Dr. A. Verma',
      notes: 'Progressive lenses prescribed',
    };

    const saleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${tokenA}`)
      .send({
        customerName: 'Kavita Das',
        customerPhone: '9876500001',
        totalCost: 5500,
        advancePaid: 3000,
        prescription: prescriptionData,
        paymentMethod: 'upi',
      });

    expect(saleRes.status).toBe(201);
    const order = saleRes.body.data.order;
    expect(order.prescription).toBeDefined();
    expect(order.prescription.visionRight).toBe('6/6');
    expect(order.prescription.visionLeft).toBe('6/7');
    expect(order.prescription.orderInvoiceNumber).toBe(order.invoiceNumber);

    // Verify Customer record in MongoDB
    const customer = await Customer.findById(order.customerId);
    expect(customer).toBeDefined();
    expect(customer.prescription).toBeDefined();
    expect(customer.prescription.sphRight).toBe('-1.50');
    expect(customer.prescription.cylRight).toBe('-0.50');
    expect(customer.prescription.visionRight).toBe('6/6');
    expect(customer.prescription.addRight).toBe('+2.00');
    expect(customer.prescription.sphLeft).toBe('-1.25');
    expect(customer.prescription.cylLeft).toBe('-0.75');
    expect(customer.prescription.visionLeft).toBe('6/7');
    expect(customer.prescription.addLeft).toBe('+2.00');
    expect(customer.prescription.doctorName).toBe('Dr. A. Verma');
    expect(customer.prescription.orderInvoiceNumber).toBe(order.invoiceNumber);
    expect(customer.prescription.orderId.toString()).toBe(order._id.toString());
  });

  it('5. Adding a second purchase with a new prescription retains the first prescription in prescriptionHistory', async () => {
    // 1. Initial sale with Rx 1
    const rx1 = {
      rightEye: { sph: '-1.00', cyl: '-0.25', axis: '90', add: '+1.50', vision: '6/6', pd: '63' },
      leftEye: { sph: '-1.00', cyl: '-0.50', axis: '90', add: '+1.50', vision: '6/6', pd: '63' },
      doctorName: 'Dr. Sen',
      notes: 'First checkup',
    };

    const firstSale = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${tokenA}`)
      .send({
        customerName: 'Deepak Mehta',
        customerPhone: '9876500002',
        totalCost: 3000,
        advancePaid: 3000,
        prescription: rx1,
      });

    expect(firstSale.status).toBe(201);
    const customerId = firstSale.body.data.order.customerId;
    const inv1 = firstSale.body.data.order.invoiceNumber;

    // 2. Second sale with Rx 2 (altered powers and vision)
    const rx2 = {
      rightEye: { sph: '-1.50', cyl: '-0.50', axis: '95', add: '+2.00', vision: '6/6', pd: '63' },
      leftEye: { sph: '-1.75', cyl: '-0.75', axis: '85', add: '+2.00', vision: '6/9', pd: '63' },
      doctorName: 'Dr. K. Iyer',
      notes: 'Vision updated after 1 year',
    };

    const secondSale = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${tokenA}`)
      .send({
        customerId,
        customerName: 'Deepak Mehta',
        customerPhone: '9876500002',
        totalCost: 4500,
        advancePaid: 4500,
        prescription: rx2,
      });

    expect(secondSale.status).toBe(201);
    const inv2 = secondSale.body.data.order.invoiceNumber;

    // Verify Customer record from MongoDB via API
    const custRes = await request(app)
      .get(`/api/v1/customers/${customerId}`)
      .set('Authorization', `Bearer ${tokenA}`);

    expect(custRes.status).toBe(200);
    const customer = custRes.body.data.customer;

    // Latest prescription is Rx 2
    expect(customer.prescription.sphRight).toBe('-1.50');
    expect(customer.prescription.sphLeft).toBe('-1.75');
    expect(customer.prescription.visionLeft).toBe('6/9');
    expect(customer.prescription.orderInvoiceNumber).toBe(inv2);
    expect(customer.prescription.doctorName).toBe('Dr. K. Iyer');

    // Prescription history contains Rx 1
    expect(customer.prescriptionHistory).toBeDefined();
    expect(customer.prescriptionHistory.length).toBeGreaterThanOrEqual(1);

    const historicalRx = customer.prescriptionHistory[0];
    expect(historicalRx.sphRight).toBe('-1.00');
    expect(historicalRx.sphLeft).toBe('-1.00');
    expect(historicalRx.orderInvoiceNumber).toBe(inv1);
    expect(historicalRx.doctorName).toBe('Dr. Sen');

    // Check that historical prescription has its own stable ID
    expect(historicalRx._id || historicalRx.id).toBeDefined();
  });

  it('6. Strict cross-shop isolation: Shop B cannot access or edit Shop A customer or prescriptions', async () => {
    // Create customer in Shop A
    const custA = await Customer.create({
      shopId: shopA._id,
      name: 'Private Client Shop A',
      phone: '9999911111',
      prescription: {
        sphRight: '-2.00',
        cylRight: '-0.50',
        visionRight: '6/6',
        sphLeft: '-2.00',
        cylLeft: '-0.50',
        visionLeft: '6/6',
      },
    });

    // 1. Shop B attempts to get Shop A customer
    const getRes = await request(app)
      .get(`/api/v1/customers/${custA._id}`)
      .set('Authorization', `Bearer ${tokenB}`);
    expect(getRes.status).toBe(404);

    // 2. Shop B attempts to list customers — should not see Shop A's customer
    const listRes = await request(app)
      .get('/api/v1/customers')
      .set('Authorization', `Bearer ${tokenB}`);
    expect(listRes.status).toBe(200);
    const found = listRes.body.data.customers.some((c) => c.phone === '9999911111');
    expect(found).toBe(false);

    // 3. Shop B attempts to update Shop A's customer
    const patchRes = await request(app)
      .patch(`/api/v1/customers/${custA._id}`)
      .set('Authorization', `Bearer ${tokenB}`)
      .send({ name: 'Hacked Customer Name' });
    expect(patchRes.status).toBe(404);

    // 4. Shop B can have their own customer with the same phone without collision
    const createB = await request(app)
      .post('/api/v1/customers')
      .set('Authorization', `Bearer ${tokenB}`)
      .send({
        name: 'Shop B Client',
        phone: '9999911111',
      });
    expect(createB.status).toBe(201);
  });
});
