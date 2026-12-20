import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import mongoose from 'mongoose';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { User } from '../../src/modules/users/user.model.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { Customer } from '../../src/modules/customers/customer.model.js';
import { Frame } from '../../src/modules/inventory/frame.model.js';
import { StockLog } from '../../src/modules/inventory/stock-log.model.js';
import { LensSection } from '../../src/modules/lenses/lens-section.model.js';
import { Order } from '../../src/modules/orders/order.model.js';
import { setMockTokenVerifier } from '../../src/config/firebase-admin.js';

/**
 * OptiManager — Phase 3: Five End-to-End Test Cases (India Regional Configuration)
 * Real database assertions against isolated test environment.
 */
describe('OptiManager — Five Real E2E Test Cases (India Region)', () => {
  let app;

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
  });

  // ===================================================================
  // TEST 1: New Shop Registration and Database Persistence
  // ===================================================================
  describe('Test 1: New shop registration and database persistence', () => {
    it('should register a new Indian shopkeeper via Google Sign-In, persist in MongoDB, and configure India defaults', async () => {
      // Mock verified Firebase Google identity from token claims
      setMockTokenVerifier((token) => {
        if (token === 'valid_indian_shopkeeper_token') {
          return {
            uid: 'firebase_in_owner_001',
            email: 'rajesh.optical@gmail.com',
            emailVerified: true,
            name: 'Rajesh Sharma',
            photoUrl: 'https://lh3.googleusercontent.com/rajesh.jpg',
          };
        }
        throw new Error('Invalid token');
      });

      // Execute registration / sign-in
      const res = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'valid_indian_shopkeeper_token' });

      // 1. Verify response status and structure
      expect(res.status).toBe(200);
      expect(res.body.success).toBe(true);
      expect(res.body.data.accessToken).toBeDefined();
      expect(res.body.data.refreshToken).toBeDefined();

      const { user: userResponse, shop: shopResponse } = res.body.data;
      expect(userResponse.email).toBe('rajesh.optical@gmail.com');
      expect(userResponse.role).toBe('owner');
      expect(shopResponse.name).toBe("Rajesh Sharma's Optical Shop");
      expect(shopResponse.currency).toBe('INR');
      expect(shopResponse.currencySymbol).toBe('₹');
      expect(shopResponse.locale).toBe('en_IN');
      expect(shopResponse.timezone).toBe('Asia/Kolkata');
      expect(shopResponse.countryCode).toBe('IN');

      // 2. Query MongoDB directly and verify database persistence
      const savedUser = await User.findOne({ firebaseUid: 'firebase_in_owner_001' });
      expect(savedUser).not.toBeNull();
      expect(savedUser.email).toBe('rajesh.optical@gmail.com');
      expect(savedUser.role).toBe('owner');
      expect(savedUser.isActive).toBe(true);

      const savedShop = await Shop.findById(savedUser.shopId);
      expect(savedShop).not.toBeNull();
      expect(savedShop.name).toBe("Rajesh Sharma's Optical Shop");
      expect(savedShop.currency).toBe('INR');
      expect(savedShop.currencyCode).toBe('INR');
      expect(savedShop.currencySymbol).toBe('₹');
      expect(savedShop.locale).toBe('en_IN');
      expect(savedShop.timezone).toBe('Asia/Kolkata');
      expect(savedShop.countryCode).toBe('IN');

      // Exactly one user and one shop exist in MongoDB
      const userCount = await User.countDocuments({});
      const shopCount = await Shop.countDocuments({});
      expect(userCount).toBe(1);
      expect(shopCount).toBe(1);
    });
  });

  // ===================================================================
  // TEST 2: Repeat Login and Duplicate Prevention
  // ===================================================================
  describe('Test 2: Repeat login and duplicate prevention', () => {
    it('should reuse existing MongoDB records on second sign-in without creating duplicates', async () => {
      setMockTokenVerifier(() => ({
        uid: 'firebase_repeat_user_002',
        email: 'vikram.optics@gmail.com',
        emailVerified: true,
        name: 'Vikram Mehta',
      }));

      // 1. First Sign-In (Registration)
      const firstRes = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'repeat_test_token_1' });
      expect(firstRes.status).toBe(200);
      const firstUserId = firstRes.body.data.user.id;
      const firstShopId = firstRes.body.data.shop.id;

      // 2. Simulate Logout
      await request(app)
        .post('/api/v1/auth/logout')
        .send({ refreshToken: firstRes.body.data.refreshToken });

      // 3. Second Sign-In with same Google account (Repeat Login)
      const secondRes = await request(app)
        .post('/api/v1/auth/firebase')
        .send({ idToken: 'repeat_test_token_2' });
      expect(secondRes.status).toBe(200);
      const secondUserId = secondRes.body.data.user.id;
      const secondShopId = secondRes.body.data.shop.id;

      // 4. Verify existing records were reused
      expect(secondUserId).toBe(firstUserId);
      expect(secondShopId).toBe(firstShopId);

      // 5. Verify NO duplicates exist in MongoDB
      const userCount = await User.countDocuments({ firebaseUid: 'firebase_repeat_user_002' });
      const shopCount = await Shop.countDocuments({});
      expect(userCount).toBe(1);
      expect(shopCount).toBe(1);
    });
  });

  // ===================================================================
  // TEST 3: Real Customer and Inventory CRUD
  // ===================================================================
  describe('Test 3: Real customer and inventory CRUD', () => {
    it('should perform full Create, Read, Update, and Delete operations for customers and frames in MongoDB', async () => {
      // Setup authenticated Indian shop owner
      const shop = await Shop.create({
        name: 'Delhi Vision Care',
        phone: '+91 98765 43210',
        email: 'info@delhivision.in',
        currency: 'INR',
        currencyCode: 'INR',
        currencySymbol: '₹',
        locale: 'en_IN',
        timezone: 'Asia/Kolkata',
        countryCode: 'IN',
      });

      const owner = await User.create({
        name: 'Amit Patel',
        email: 'amit@delhivision.in',
        firebaseUid: 'uid_amit_crud',
        role: 'owner',
        shopId: shop._id,
        isActive: true,
      });

      setMockTokenVerifier(() => ({
        uid: 'uid_amit_crud',
        email: 'amit@delhivision.in',
        emailVerified: true,
        name: 'Amit Patel',
      }));

      const authRes = await request(app).post('/api/v1/auth/firebase').send({ idToken: 'amit_token' });
      const token = authRes.body.data.accessToken;

      // --- Customer CRUD ---
      // 1. Create Customer
      const createCustRes = await request(app)
        .post('/api/v1/customers')
        .set('Authorization', `Bearer ${token}`)
        .send({
          name: 'Pooja Verma',
          phone: '+91 91234 56789',
          email: 'pooja.verma@example.com',
          address: 'Connaught Place, New Delhi',
          city: 'New Delhi',
          prescription: {
            sphRight: '-1.50',
            cylRight: '-0.50',
            axisRight: '90',
            sphLeft: '-1.75',
            cylLeft: '-0.25',
            axisLeft: '85',
            pd: '63',
          },
        });
      expect(createCustRes.status).toBe(201);
      const customerId = createCustRes.body.data.customer.id;

      // 2. Read Customer back from MongoDB
      const dbCust = await Customer.findById(customerId);
      expect(dbCust).not.toBeNull();
      expect(dbCust.name).toBe('Pooja Verma');
      expect(dbCust.prescription.sphRight).toBe('-1.50');
      expect(dbCust.shopId.toString()).toBe(shop._id.toString());

      // 3. Update Customer
      const updateCustRes = await request(app)
        .patch(`/api/v1/customers/${customerId}`)
        .set('Authorization', `Bearer ${token}`)
        .send({
          address: 'Greater Kailash, New Delhi',
          notes: 'Prefers lightweight titanium frames',
        });
      expect(updateCustRes.status).toBe(200);
      const updatedCust = await Customer.findById(customerId);
      expect(updatedCust.address).toBe('Greater Kailash, New Delhi');
      expect(updatedCust.notes).toBe('Prefers lightweight titanium frames');

      // --- Frame Inventory CRUD ---
      // 4. Create Frame Product with Indian pricing
      const createFrameRes = await request(app)
        .post('/api/v1/inventory/frames')
        .set('Authorization', `Bearer ${token}`)
        .send({
          name: 'Classic Aviator Gold',
          brand: 'Ray-Ban',
          sku: 'RB-3025-GOLD',
          category: 'Full Rim',
          color: 'Gold / Brown',
          purchasePrice: 4500, // ₹4,500.00
          sellingPrice: 7500,  // ₹7,500.00
          stockQuantity: 12,
          minStockAlert: 3,
        });
      expect(createFrameRes.status).toBe(201);
      const frameId = createFrameRes.body.data.frame.id;

      // 5. Read Frame from MongoDB
      const dbFrame = await Frame.findById(frameId);
      expect(dbFrame.sku).toBe('RB-3025-GOLD');
      expect(dbFrame.sellingPrice).toBe(7500);
      expect(dbFrame.stockQuantity).toBe(12);

      // Verify audit stock log was created
      const log = await StockLog.findOne({ shopId: shop._id, productName: 'Classic Aviator Gold' });
      expect(log).not.toBeNull();
      expect(log.quantityChanged).toBe(12);

      // 6. Adjust Stock Quantity
      const adjustRes = await request(app)
        .patch(`/api/v1/inventory/frames/${frameId}/stock`)
        .set('Authorization', `Bearer ${token}`)
        .send({ newQuantity: 15, reason: 'New shipment arrival' });
      expect(adjustRes.status).toBe(200);
      const recheckedFrame = await Frame.findById(frameId);
      expect(recheckedFrame.stockQuantity).toBe(15);

      // 7. Delete Test Records and Verify Clean Removal
      const delCustRes = await request(app)
        .delete(`/api/v1/customers/${customerId}`)
        .set('Authorization', `Bearer ${token}`);
      expect(delCustRes.status).toBe(200);
      expect(await Customer.findById(customerId)).toBeNull();

      const delFrameRes = await request(app)
        .delete(`/api/v1/inventory/frames/${frameId}`)
        .set('Authorization', `Bearer ${token}`);
      expect(delFrameRes.status).toBe(200);
      expect(await Frame.findById(frameId)).toBeNull();
    });
  });

  // ===================================================================
  // TEST 4: Sales, Billing, and INR Calculations
  // ===================================================================
  describe('Test 4: Sales, billing, and INR calculations', () => {
    it('should create a sale, verify INR arithmetic & GST, decrement inventory, and update dashboard metrics', async () => {
      // 1. Create shop with Indian settings & 18% GST configuration
      const shop = await Shop.create({
        name: 'Mumbai Eye Opticians',
        phone: '+91 99887 76655',
        currency: 'INR',
        currencyCode: 'INR',
        currencySymbol: '₹',
        locale: 'en_IN',
        timezone: 'Asia/Kolkata',
        countryCode: 'IN',
        settings: { taxPercentage: 18, invoicePrefix: 'MUM-' },
      });

      const user = await User.create({
        name: 'Suresh Kumar',
        email: 'suresh@mumbaieye.in',
        firebaseUid: 'uid_suresh_sales',
        role: 'owner',
        shopId: shop._id,
        isActive: true,
      });

      setMockTokenVerifier(() => ({
        uid: 'uid_suresh_sales',
        email: 'suresh@mumbaieye.in',
        emailVerified: true,
        name: 'Suresh Kumar',
      }));

      const authRes = await request(app).post('/api/v1/auth/firebase').send({ idToken: 'suresh_token' });
      const token = authRes.body.data.accessToken;

      // 2. Create customer in MongoDB
      const customer = await Customer.create({
        shopId: shop._id,
        name: 'Ananya Deshmukh',
        phone: '+91 98200 12345',
        city: 'Mumbai',
      });

      // 3. Create frame inventory with 10 units in stock
      const frame = await Frame.create({
        shopId: shop._id,
        name: 'Titan Titanium Rimless',
        brand: 'Titan Eye+',
        sku: 'TTN-RIM-101',
        category: 'Rimless',
        purchasePrice: 2000,
        sellingPrice: 4000, // ₹4,000.00
        stockQuantity: 10,
        minStockAlert: 2,
      });

      // 4. Create Sale:
      // Frame: 1 @ ₹4,000.00
      // Lens: 1 @ ₹2,200.00 (Blue Cut Single Vision)
      // Subtotal = ₹6,200.00
      // Discount = ₹200.00
      // Taxable amount = ₹6,000.00
      // 18% GST = ₹1,080.00
      // Net Total = ₹7,080.00
      // Advance Paid = ₹5,000.00
      // Remaining Amount = ₹2,080.00 (partial)
      const saleRes = await request(app)
        .post('/api/v1/sales')
        .set('Authorization', `Bearer ${token}`)
        .send({
          customerId: customer._id.toString(),
          items: [
            { title: 'Titan Titanium Rimless (TTN-RIM-101)', category: 'Frame', price: 4000, quantity: 1, productId: frame._id.toString() },
            { title: 'Blue Cut Hydrophobic Single Vision 1.56', category: 'Lens', price: 2200, quantity: 1 },
          ],
          discount: 200,
          tax: 1080, // 18% GST
          paidAmount: 5000,
          paymentMethod: 'upi',
          notes: 'Customer paid ₹5,000 via Google Pay UPI. Balance on delivery.',
        });

      expect(saleRes.status).toBe(201);
      const createdOrder = saleRes.body.data.order;
      expect(createdOrder.subtotal).toBe(6200);
      expect(createdOrder.discount).toBe(200);
      expect(createdOrder.tax).toBe(1080);
      expect(createdOrder.total).toBe(7080);
      expect(createdOrder.paidAmount).toBe(5000);
      expect(createdOrder.remainingAmount).toBe(2080);
      expect(createdOrder.paymentStatus).toBe('partial');
      expect(createdOrder.paymentMethod).toBe('upi');

      // 5. Verify Frame stock was decremented from 10 to 9 in MongoDB
      const updatedFrame = await Frame.findById(frame._id);
      expect(updatedFrame.stockQuantity).toBe(9);

      // Verify StockLog audit record was created for SALE DEDUCTION
      const deductionLog = await StockLog.findOne({ shopId: shop._id, type: 'SALE DEDUCTION' });
      expect(deductionLog).not.toBeNull();
      expect(deductionLog.quantityChanged).toBe(-1);
      expect(deductionLog.newStock).toBe(9);

      // 6. Verify Customer spending metrics were updated
      const updatedCustomer = await Customer.findById(customer._id);
      expect(updatedCustomer.totalSpent).toBe(7080);
      expect(updatedCustomer.totalOrdersCount).toBe(1);

      // 7. Verify Dashboard Analytics endpoint reflects the exact real values in INR
      const dashRes = await request(app)
        .get('/api/v1/dashboard/metrics')
        .set('Authorization', `Bearer ${token}`);

      expect(dashRes.status).toBe(200);
      const { metrics, shop: dashShop } = dashRes.body.data;
      expect(metrics.totalSales).toBe(7080);
      expect(metrics.todaySales).toBe(7080);
      expect(metrics.pendingPayments).toBe(2080);
      expect(metrics.totalCustomers).toBe(1);
      expect(metrics.totalOrders).toBe(1);
      expect(dashShop.currency).toBe('INR');
      expect(dashShop.currencySymbol).toBe('₹');
    });
  });

  // ===================================================================
  // TEST 5: Isolation, Security, and Persistence Across Restarts
  // ===================================================================
  describe('Test 5: Isolation, security, and persistence', () => {
    it('should deny unauthorized access, reject cross-shop data tampering, and persist data across server restarts', async () => {
      // 1. Unauthorized request without token must be rejected (401)
      const noAuthRes = await request(app).get('/api/v1/customers');
      expect(noAuthRes.status).toBe(401);

      // Request with invalid token must be rejected (401)
      const badTokenRes = await request(app)
        .get('/api/v1/customers')
        .set('Authorization', 'Bearer invalid_signature_token');
      expect(badTokenRes.status).toBe(401);

      // 2. Create Shop A with customer A
      const shopA = await Shop.create({
        name: 'Shop A Opticals', phone: '+91 11111 00001', currency: 'INR',
      });
      const userA = await User.create({
        name: 'Owner A', email: 'ownerA@shop.com', firebaseUid: 'uid_shop_a',
        role: 'owner', shopId: shopA._id, isActive: true,
      });
      const custA = await Customer.create({
        shopId: shopA._id, name: 'Customer In Shop A', phone: '+91 11111 22222',
      });

      // Create Shop B with user B
      const shopB = await Shop.create({
        name: 'Shop B Opticals', phone: '+91 22222 00002', currency: 'INR',
      });
      const userB = await User.create({
        name: 'Owner B', email: 'ownerB@shop.com', firebaseUid: 'uid_shop_b',
        role: 'owner', shopId: shopB._id, isActive: true,
      });

      // Obtain token for User B
      setMockTokenVerifier(() => ({ uid: 'uid_shop_b', email: 'ownerB@shop.com', emailVerified: true }));
      const authBRes = await request(app).post('/api/v1/auth/firebase').send({ idToken: 'valid_token_payload_b' });
      expect(authBRes.status).toBe(200);
      const tokenB = authBRes.body.data.accessToken;

      // 3. Cross-Tenant Security: User B tries to view or edit Customer A from Shop A
      const crossGetRes = await request(app)
        .get(`/api/v1/customers/${custA._id}`)
        .set('Authorization', `Bearer ${tokenB}`);
      expect(crossGetRes.status).toBe(404); // Scoped by shopId — Customer A does not exist in Shop B!

      const crossPatchRes = await request(app)
        .patch(`/api/v1/customers/${custA._id}`)
        .set('Authorization', `Bearer ${tokenB}`)
        .send({ name: 'Hacked Name' });
      expect(crossPatchRes.status).toBe(404);

      // Verify Customer A was NOT modified
      const pristineCustA = await Customer.findById(custA._id);
      expect(pristineCustA.name).toBe('Customer In Shop A');

      // 4. Persistence across server restarts:
      // Simulate backend restart by creating a completely new Express application instance
      const restartedApp = createApp();

      // Access User A's data on restarted app
      setMockTokenVerifier(() => ({ uid: 'uid_shop_a', email: 'ownerA@shop.com', emailVerified: true }));
      const authARes = await request(restartedApp).post('/api/v1/auth/firebase').send({ idToken: 'valid_token_payload_a' });
      expect(authARes.status).toBe(200);
      const tokenA = authARes.body.data.accessToken;

      const customerListRes = await request(restartedApp)
        .get('/api/v1/customers')
        .set('Authorization', `Bearer ${tokenA}`);
      expect(customerListRes.status).toBe(200);
      expect(customerListRes.body.data.customers.length).toBe(1);
      expect(customerListRes.body.data.customers[0].name).toBe('Customer In Shop A');

      // 5. Empty State Verification: Shop B has zero customers and zero sales
      const emptyDashRes = await request(restartedApp)
        .get('/api/v1/dashboard/metrics')
        .set('Authorization', `Bearer ${tokenB}`);
      expect(emptyDashRes.status).toBe(200);
      expect(emptyDashRes.body.data.metrics.totalSales).toBe(0);
      expect(emptyDashRes.body.data.metrics.todaySales).toBe(0);
      expect(emptyDashRes.body.data.metrics.totalCustomers).toBe(0);
      expect(emptyDashRes.body.data.metrics.totalOrders).toBe(0);
      expect(emptyDashRes.body.data.recentOrders).toEqual([]);
    });
  });
});
