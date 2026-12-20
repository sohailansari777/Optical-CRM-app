import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { Customer } from '../../src/modules/customers/customer.model.js';
import { Order } from '../../src/modules/orders/order.model.js';
import { setMockTokenVerifier } from '../../src/config/firebase-admin.js';

describe('Prescription Axis (°) Validation and Persistence Integration Tests', () => {
  let app;
  let shop;
  let token;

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

    setMockTokenVerifier((t) => {
      if (t === 'token_axis_shop') {
        return {
          uid: 'uid_axis_shop',
          email: 'axis@optimanager.test',
          emailVerified: true,
          name: 'Axis Shop Owner',
        };
      }
      throw new Error('Invalid token');
    });

    const res = await request(app)
      .post('/api/v1/auth/firebase')
      .send({ idToken: 'token_axis_shop' });
    token = res.body.data.accessToken;
    shop = await Shop.findById(res.body.data.shop.id || res.body.data.shop._id);
  });

  it('1. Successfully saves and returns Axis (0° to 180°) in sale and prescription', async () => {
    const salePayload = {
      customerName: 'Aarav Patel',
      customerPhone: '9820011223',
      customerAddress: '42 Marine Drive, Mumbai',
      frameName: 'Oakley Holbrook',
      lensName: 'Anti-Glare 1.61',
      totalCost: 5500,
      advancePaid: 2000,
      paymentMethod: 'upi',
      prescription: {
        sphRight: '+1.50',
        cylRight: '-0.75',
        axisRight: '90',
        visionRight: '6/6',
        addRight: '+2.00',
        sphLeft: '-0.50',
        cylLeft: '-1.25',
        axisLeft: '0', // 0 is valid
        visionLeft: '6/6',
        addLeft: '+2.00',
        doctorName: 'Dr. Ophthal',
      },
    };

    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${token}`)
      .send(salePayload);

    expect(res.status).toBe(201);
    const orderData = res.body.order || res.body.data?.order;
    expect(orderData).toBeDefined();
    expect(orderData.prescription).toBeDefined();
    expect(orderData.prescription.axisRight).toBe('90');
    expect(orderData.prescription.axisLeft).toBe('0');
    expect(orderData.prescription.rightEye.axis).toBe('90');
    expect(orderData.prescription.leftEye.axis).toBe('0');

    // Verify Customer record also has the prescription with Axis
    const customer = await Customer.findOne({ shopId: shop._id, phone: '9820011223' });
    expect(customer).toBeDefined();
    expect(customer.prescription.axisRight).toBe('90');
    expect(customer.prescription.axisLeft).toBe('0');
    const rxJson = customer.prescription.toJSON();
    expect(rxJson.rightEye.axis).toBe('90');
    expect(rxJson.leftEye.axis).toBe('0');
  });

  it('2. Supports 180° boundary and degree symbol stripping', async () => {
    const salePayload = {
      customerName: 'Kavita Roy',
      customerPhone: '9830044556',
      totalCost: 4000,
      advancePaid: 4000,
      paymentMethod: 'cash',
      prescription: {
        sphRight: '-2.00',
        cylRight: '-0.50',
        axisRight: '180°', // Boundary 180 with degree symbol
        visionRight: '6/6',
        addRight: '',
        sphLeft: '-1.75',
        cylLeft: '-0.25',
        axisLeft: '180',
        visionLeft: '6/6',
        addLeft: '',
      },
    };

    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${token}`)
      .send(salePayload);

    expect(res.status).toBe(201);
    const orderData = res.body.order || res.body.data?.order;
    expect(orderData.prescription.axisRight).toBe('180');
    expect(orderData.prescription.axisLeft).toBe('180');
  });

  it('3. Rejects invalid Axis values greater than 180 or negative', async () => {
    // Greater than 180
    const invalidHigh = {
      customerName: 'Invalid Axis User',
      customerPhone: '9899988877',
      totalCost: 3000,
      advancePaid: 1000,
      paymentMethod: 'cash',
      prescription: {
        sphRight: '+1.00',
        cylRight: '-0.50',
        axisRight: '185', // Invalid
      },
    };

    const resHigh = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${token}`)
      .send(invalidHigh);

    expect(resHigh.status).toBe(400);
    const msgHigh = resHigh.body.error?.message || resHigh.body.message;
    expect(msgHigh).toContain('Axis must be a numeric value between 0° and 180°');

    // Negative value
    const invalidNegative = {
      customerName: 'Invalid Negative User',
      customerPhone: '9899988878',
      totalCost: 3000,
      advancePaid: 1000,
      paymentMethod: 'cash',
      prescription: {
        sphLeft: '+1.00',
        cylLeft: '-0.50',
        axisLeft: '-10', // Invalid
      },
    };

    const resNeg = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${token}`)
      .send(invalidNegative);

    expect(resNeg.status).toBe(400);
    const msgNeg = resNeg.body.error?.message || resNeg.body.message;
    expect(msgNeg).toContain('Axis must be a numeric value between 0° and 180°');
  });

  it('4. Allows blank Axis and never invents or infers a value', async () => {
    const salePayload = {
      customerName: 'Blank Axis User',
      customerPhone: '9811122233',
      totalCost: 2500,
      advancePaid: 2500,
      paymentMethod: 'cash',
      prescription: {
        sphRight: '+0.75',
        cylRight: '',
        axisRight: '', // Blank
        visionRight: '6/6',
        addRight: '',
        sphLeft: '+0.50',
        cylLeft: '',
        axisLeft: '', // Blank
        visionLeft: '6/6',
        addLeft: '',
      },
    };

    const res = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${token}`)
      .send(salePayload);

    expect(res.status).toBe(201);
    const orderData = res.body.order || res.body.data?.order;
    expect(orderData.prescription.axisRight).toBe('');
    expect(orderData.prescription.axisLeft).toBe('');
    expect(orderData.prescription.rightEye.axis).toBe('');
    expect(orderData.prescription.leftEye.axis).toBe('');
  });

  it('5. Legacy records without Axis continue to load and return without errors', async () => {
    // Manually insert a legacy customer without Axis
    const legacyCustomer = await Customer.create({
      shopId: shop._id,
      name: 'Legacy Patient',
      phone: '9877766655',
      prescription: {
        sphRight: '+2.00',
        cylRight: '-1.00',
        // axisRight is omitted
        visionRight: '6/6',
        sphLeft: '+1.75',
        cylLeft: '-0.50',
        // axisLeft is omitted
        visionLeft: '6/6',
      },
    });

    const res = await request(app)
      .get(`/api/v1/customers/${legacyCustomer._id}`)
      .set('Authorization', `Bearer ${token}`);

    expect(res.status).toBe(200);
    const customerData = res.body.data.customer;
    expect(customerData.prescription).toBeDefined();
    expect(customerData.prescription.rightEye.axis).toBe('');
    expect(customerData.prescription.leftEye.axis).toBe('');
  });
});
