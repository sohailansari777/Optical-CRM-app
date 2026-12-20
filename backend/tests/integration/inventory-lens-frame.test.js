import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { Frame } from '../../src/modules/inventory/frame.model.js';
import { LensStock } from '../../src/modules/lenses/lens-stock.model.js';
import { LensSection } from '../../src/modules/lenses/lens-section.model.js';
import { Order } from '../../src/modules/orders/order.model.js';
import { StockLog } from '../../src/modules/inventory/stock-log.model.js';
import { setMockTokenVerifier } from '../../src/config/firebase-admin.js';

describe('Lens and Frame Stock Management Integration Tests', () => {
  let app;
  let shopA;
  let shopB;
  let ownerAToken;
  let ownerBToken;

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
      if (token === 'owner_a_token') {
        return {
          uid: 'owner_firebase_a',
          email: 'ownerA@opticare.test',
          emailVerified: true,
          name: 'Owner A',
        };
      }
      if (token === 'owner_b_token') {
        return {
          uid: 'owner_firebase_b',
          email: 'ownerB@visionworld.test',
          emailVerified: true,
          name: 'Owner B',
        };
      }
      throw new Error('Invalid token');
    });

    // 1. Authenticate Shop A
    const authA = await request(app)
      .post('/api/v1/auth/firebase')
      .send({ idToken: 'owner_a_token' });
    ownerAToken = authA.body.data.accessToken;
    shopA = await Shop.findById(authA.body.data.shop.id || authA.body.data.shop._id);

    // 2. Authenticate Shop B
    const authB = await request(app)
      .post('/api/v1/auth/firebase')
      .send({ idToken: 'owner_b_token' });
    ownerBToken = authB.body.data.accessToken;
    shopB = await Shop.findById(authB.body.data.shop.id || authB.body.data.shop._id);
  });

  describe('Frame Inventory Management', () => {
    it('creates frame stock, persists to MongoDB, and verifies fields', async () => {
      const res = await request(app)
        .post('/api/v1/inventory/frames')
        .set('Authorization', `Bearer ${ownerAToken}`)
        .send({
          name: 'Ray-Ban Aviator Classic',
          brand: 'Ray-Ban',
          modelNumber: 'RB3025',
          sku: 'RB3025-001-58',
          barcode: '805289602057',
          category: 'Full Rim',
          color: 'Gold / Green Classic G-15',
          size: '58-14-135',
          material: 'Metal',
          supplier: 'Luxottica India',
          purchasePrice: 4200,
          sellingPrice: 7590,
          stockQuantity: 15,
          minStockAlert: 3,
        });

      expect(res.status).toBe(201);
      expect(res.body.success).toBe(true);
      expect(res.body.data.frame.name).toBe('Ray-Ban Aviator Classic');
      expect(res.body.data.frame.sku).toBe('RB3025-001-58');

      // Verify in MongoDB
      const frameInDb = await Frame.findOne({ shopId: shopA._id, sku: 'RB3025-001-58' });
      expect(frameInDb).toBeDefined();
      expect(frameInDb.stockQuantity).toBe(15);
      expect(frameInDb.purchasePrice).toBe(4200);
      expect(frameInDb.sellingPrice).toBe(7590);
      expect(frameInDb.supplier).toBe('Luxottica India');

      // Verify StockLog created
      const log = await StockLog.findOne({ shopId: shopA._id, productName: 'Ray-Ban Aviator Classic' });
      expect(log).toBeDefined();
      expect(log.type).toBe('STOCK ADD');
      expect(log.quantityChanged).toBe(15);
    });

    it('rejects duplicate SKU within the same shop', async () => {
      await Frame.create({
        shopId: shopA._id,
        name: 'Existing Frame',
        brand: 'BrandX',
        sku: 'SKU-DUP-1',
        purchasePrice: 1000,
        sellingPrice: 2000,
        stockQuantity: 5,
      });

      const res = await request(app)
        .post('/api/v1/inventory/frames')
        .set('Authorization', `Bearer ${ownerAToken}`)
        .send({
          name: 'Another Frame',
          brand: 'BrandY',
          sku: 'SKU-DUP-1',
          purchasePrice: 1200,
          sellingPrice: 2200,
        });

      expect(res.status).toBe(409);
      expect(res.body.success).toBe(false);
      expect(res.body.error.code).toBe('DUPLICATE_SKU');
    });

    it('edits quantities and prices and verifies updated values in MongoDB', async () => {
      const frame = await Frame.create({
        shopId: shopA._id,
        name: 'Titan Titanium Lite',
        brand: 'Titan',
        sku: 'TT-LITE-01',
        purchasePrice: 2000,
        sellingPrice: 3500,
        stockQuantity: 10,
        minStockAlert: 2,
      });

      // Update price and details
      const updateRes = await request(app)
        .patch(`/api/v1/inventory/frames/${frame._id}`)
        .set('Authorization', `Bearer ${ownerAToken}`)
        .send({
          sellingPrice: 3999,
          purchasePrice: 2100,
          color: 'Matte Gunmetal',
        });

      expect(updateRes.status).toBe(200);
      expect(updateRes.body.data.frame.sellingPrice).toBe(3999);

      // Adjust stock quantity
      const stockRes = await request(app)
        .patch(`/api/v1/inventory/frames/${frame._id}/stock`)
        .set('Authorization', `Bearer ${ownerAToken}`)
        .send({
          newQuantity: 18,
          reason: 'Supplier replenishment batch #89',
        });

      expect(stockRes.status).toBe(200);
      expect(stockRes.body.data.frame.stockQuantity).toBe(18);

      // Verify in MongoDB
      const reloaded = await Frame.findById(frame._id);
      expect(reloaded.sellingPrice).toBe(3999);
      expect(reloaded.purchasePrice).toBe(2100);
      expect(reloaded.stockQuantity).toBe(18);
    });

    it('rejects negative stock updates and invalid quantities', async () => {
      const frame = await Frame.create({
        shopId: shopA._id,
        name: 'Vogue Chic',
        brand: 'Vogue',
        sku: 'VG-CHIC-01',
        purchasePrice: 1500,
        sellingPrice: 2800,
        stockQuantity: 5,
      });

      const res = await request(app)
        .patch(`/api/v1/inventory/frames/${frame._id}/stock`)
        .set('Authorization', `Bearer ${ownerAToken}`)
        .send({
          newQuantity: -5,
          reason: 'Invalid reduction',
        });

      expect(res.status).toBe(400);
      expect(res.body.error.code).toBe('INVALID_QUANTITY');
    });

    it('enforces shop data isolation on frame access and deletion', async () => {
      const frameA = await Frame.create({
        shopId: shopA._id,
        name: 'Shop A Exclusive',
        brand: 'Exclusive',
        sku: 'EXCL-A',
        purchasePrice: 1000,
        sellingPrice: 2000,
        stockQuantity: 10,
      });

      // Owner B attempts to view Shop A's frame
      const getRes = await request(app)
        .get(`/api/v1/inventory/frames/${frameA._id}`)
        .set('Authorization', `Bearer ${ownerBToken}`);

      expect(getRes.status).toBe(404);

      // Owner B attempts to modify Shop A's frame
      const patchRes = await request(app)
        .patch(`/api/v1/inventory/frames/${frameA._id}`)
        .set('Authorization', `Bearer ${ownerBToken}`)
        .send({ sellingPrice: 500 });

      expect(patchRes.status).toBe(404);

      // Owner B attempts to delete Shop A's frame
      const deleteRes = await request(app)
        .delete(`/api/v1/inventory/frames/${frameA._id}`)
        .set('Authorization', `Bearer ${ownerBToken}`);

      expect(deleteRes.status).toBe(404);

      // Verify frame still exists in Shop A
      const frameCheck = await Frame.findById(frameA._id);
      expect(frameCheck).toBeDefined();
    });
  });

  describe('Lens Inventory and Section Management', () => {
    it('creates lens stock record and verifies persistence in MongoDB', async () => {
      const res = await request(app)
        .post('/api/v1/lenses/stock')
        .set('Authorization', `Bearer ${ownerAToken}`)
        .send({
          name: 'Essilor Crizal Prevencia 1.60',
          lensType: 'Single Vision',
          coating: 'Blue Cut AR',
          boxNumber: 'Box 1: Blue Cut Premium',
          sph: '-2.50',
          cyl: '-0.75',
          add: '0.00',
          quantity: 20,
          minStockAlert: 4,
          purchasePrice: 2200,
          sellingPrice: 4500,
          supplier: 'Essilor India',
          sku: 'CRZ-PREV-160',
        });

      expect(res.status).toBe(201);
      expect(res.body.success).toBe(true);
      expect(res.body.data.lens.name).toBe('Essilor Crizal Prevencia 1.60');

      // Verify in MongoDB
      const lensInDb = await LensStock.findOne({ shopId: shopA._id, sku: 'CRZ-PREV-160' });
      expect(lensInDb).toBeDefined();
      expect(lensInDb.quantity).toBe(20);
      expect(lensInDb.sph).toBe('-2.50');
      expect(lensInDb.cyl).toBe('-0.75');
      expect(lensInDb.purchasePrice).toBe(2200);
      expect(lensInDb.sellingPrice).toBe(4500);
    });

    it('persists dynamic lens section spreadsheet with custom columns and rows', async () => {
      const res = await request(app)
        .post('/api/v1/lenses/sections')
        .set('Authorization', `Bearer ${ownerAToken}`)
        .send({
          name: 'Box 7: Photochromic Lenses',
          boxNumber: 'Box 7',
          category: 'Photochromic',
          columns: [
            { columnId: 'col_idx', name: 'No.', type: 'number' },
            { columnId: 'col_name', name: 'Lens Name', type: 'text', required: true },
            { columnId: 'col_sph', name: 'SPH', type: 'text' },
            { columnId: 'col_cyl', name: 'CYL', type: 'text' },
            { columnId: 'col_price', name: 'Selling Price (₹)', type: 'currency' },
            { columnId: 'col_stock', name: 'Stock Quantity', type: 'stock', isStockLinked: true },
          ],
          rows: [
            {
              rowId: 'row_photo_1',
              cells: {
                col_idx: '1',
                col_name: 'Transitions Gen S Grey 1.56',
                col_sph: '-1.00',
                col_cyl: '-0.50',
                col_price: '3800',
                col_stock: '16',
              },
            },
          ],
        });

      expect(res.status).toBe(201);
      expect(res.body.data.section.name).toBe('Box 7: Photochromic Lenses');

      // Verify section in MongoDB
      const secInDb = await LensSection.findOne({ shopId: shopA._id, name: 'Box 7: Photochromic Lenses' });
      expect(secInDb).toBeDefined();
      expect(secInDb.rows).toHaveLength(1);

      // Verify automatically synchronized LensStock record
      const lensInDb = await LensStock.findOne({ shopId: shopA._id, rowId: 'row_photo_1' });
      expect(lensInDb).toBeDefined();
      expect(lensInDb.name).toBe('Transitions Gen S Grey 1.56');
      expect(lensInDb.quantity).toBe(16);
    });

    it('edits lens stock quantity and prices via API and verifies in MongoDB', async () => {
      const lens = await LensStock.create({
        shopId: shopA._id,
        name: 'Hoya BlueControl 1.50',
        lensType: 'Single Vision',
        sellingPrice: 2600,
        purchasePrice: 1300,
        quantity: 10,
      });

      // Update price
      const updateRes = await request(app)
        .patch(`/api/v1/lenses/stock/${lens._id}`)
        .set('Authorization', `Bearer ${ownerAToken}`)
        .send({
          sellingPrice: 2900,
          purchasePrice: 1400,
          coating: 'Hi-Vision LongLife',
        });

      expect(updateRes.status).toBe(200);
      expect(updateRes.body.data.lens.sellingPrice).toBe(2900);

      // Adjust stock
      const stockRes = await request(app)
        .patch(`/api/v1/lenses/stock/${lens._id}/stock`)
        .set('Authorization', `Bearer ${ownerAToken}`)
        .send({
          newQuantity: 25,
          reason: 'Supplier stock shipment',
        });

      expect(stockRes.status).toBe(200);
      expect(stockRes.body.data.lens.quantity).toBe(25);

      const reloaded = await LensStock.findById(lens._id);
      expect(reloaded.sellingPrice).toBe(2900);
      expect(reloaded.quantity).toBe(25);
    });

    it('enforces cross-shop isolation on lens stock and sections', async () => {
      const lensA = await LensStock.create({
        shopId: shopA._id,
        name: 'Shop A Only Lens',
        sellingPrice: 1500,
        quantity: 10,
      });

      const secA = await LensSection.create({
        shopId: shopA._id,
        name: 'Shop A Section',
        columns: [],
        rows: [],
      });

      // Owner B attempts to view or modify
      const getLensRes = await request(app)
        .get(`/api/v1/lenses/stock/${lensA._id}`)
        .set('Authorization', `Bearer ${ownerBToken}`);
      expect(getLensRes.status).toBe(404);

      const getSecRes = await request(app)
        .get(`/api/v1/lenses/sections/${secA._id}`)
        .set('Authorization', `Bearer ${ownerBToken}`);
      expect(getSecRes.status).toBe(404);
    });
  });

  describe('Stock Transactions and Sales Integration', () => {
    it('consumes frame and lens stock exactly once on completed sale', async () => {
      const frame = await Frame.create({
        shopId: shopA._id,
        name: 'Fastrack Sporty Rectangular',
        brand: 'Fastrack',
        sku: 'FT-SPORT-01',
        purchasePrice: 1200,
        sellingPrice: 2500,
        stockQuantity: 10,
      });

      const lens = await LensStock.create({
        shopId: shopA._id,
        name: 'Blue Block Hydrophobic 1.56',
        lensType: 'Blue Block',
        purchasePrice: 900,
        sellingPrice: 1800,
        quantity: 12,
      });

      const saleRes = await request(app)
        .post('/api/v1/sales')
        .set('Authorization', `Bearer ${ownerAToken}`)
        .send({
          customerName: 'Rahul Dravid',
          customerPhone: '9876500001',
          frameName: 'Fastrack Sporty Rectangular',
          lensName: 'Blue Block Hydrophobic 1.56',
          totalCost: 4300,
          advancePaid: 4300,
          paymentMethod: 'upi',
        });

      expect(saleRes.status).toBe(201);
      expect(saleRes.body.success).toBe(true);

      // Verify Frame stock was decremented exactly once: 10 - 1 = 9
      const reloadedFrame = await Frame.findById(frame._id);
      expect(reloadedFrame.stockQuantity).toBe(9);

      // Verify Lens stock was decremented exactly once: 12 - 1 = 11
      const reloadedLens = await LensStock.findById(lens._id);
      expect(reloadedLens.quantity).toBe(11);

      // Verify order has inventoryDeducted = true
      const order = await Order.findById(saleRes.body.data.order.id || saleRes.body.data.order._id);
      expect(order.inventoryDeducted).toBe(true);

      // Verify StockLog entries created
      const frameLog = await StockLog.findOne({ shopId: shopA._id, productName: frame.name, type: 'SALE DEDUCTION' });
      expect(frameLog).toBeDefined();
      expect(frameLog.quantityChanged).toBe(-1);
      expect(frameLog.newStock).toBe(9);

      const lensLog = await StockLog.findOne({ shopId: shopA._id, productName: lens.name, type: 'SALE DEDUCTION' });
      expect(lensLog).toBeDefined();
      expect(lensLog.quantityChanged).toBe(-1);
      expect(lensLog.newStock).toBe(11);
    });

    it('rejects sale when stock is insufficient and does not deduct partial stock', async () => {
      const frame = await Frame.create({
        shopId: shopA._id,
        name: 'Low Stock Frame',
        brand: 'BrandX',
        sku: 'SKU-LOW-1',
        purchasePrice: 1000,
        sellingPrice: 2000,
        stockQuantity: 1,
      });

      const saleRes = await request(app)
        .post('/api/v1/sales')
        .set('Authorization', `Bearer ${ownerAToken}`)
        .send({
          customerName: 'Customer Test',
          customerPhone: '9876500002',
          items: [
            {
              title: 'Low Stock Frame',
              category: 'Frame',
              price: 2000,
              quantity: 2, // Requesting 2 when only 1 available!
              productId: frame._id.toString(),
            },
          ],
          totalCost: 4000,
          advancePaid: 4000,
          paymentMethod: 'cash',
        });

      expect(saleRes.status).toBe(400);
      expect(saleRes.body.error.code).toBe('INSUFFICIENT_STOCK');

      // Verify stock was NOT decremented
      const checkFrame = await Frame.findById(frame._id);
      expect(checkFrame.stockQuantity).toBe(1);
    });

    it('restores frame and lens inventory when order is cancelled with restockInventory', async () => {
      const frame = await Frame.create({
        shopId: shopA._id,
        name: 'Oakley Pitchman R',
        brand: 'Oakley',
        sku: 'OX8105-01',
        purchasePrice: 4000,
        sellingPrice: 6500,
        stockQuantity: 5,
      });

      const lens = await LensStock.create({
        shopId: shopA._id,
        name: 'Essilor Single Vision 1.60',
        purchasePrice: 1500,
        sellingPrice: 3000,
        quantity: 8,
      });

      // Complete sale: 1 frame, 1 lens
      const saleRes = await request(app)
        .post('/api/v1/sales')
        .set('Authorization', `Bearer ${ownerAToken}`)
        .send({
          customerName: 'Vikas Sharma',
          customerPhone: '9876500003',
          frameName: 'Oakley Pitchman R',
          lensName: 'Essilor Single Vision 1.60',
          totalCost: 9500,
          advancePaid: 5000,
          paymentMethod: 'cash',
        });

      expect(saleRes.status).toBe(201);
      const orderId = saleRes.body.data.order.id || saleRes.body.data.order._id;

      // Frame stock is now 4, Lens stock is now 7
      expect((await Frame.findById(frame._id)).stockQuantity).toBe(4);
      expect((await LensStock.findById(lens._id)).quantity).toBe(7);

      // Cancel order with restock
      const cancelRes = await request(app)
        .post(`/api/v1/sales/${orderId}/cancel`)
        .set('Authorization', `Bearer ${ownerAToken}`)
        .send({
          reason: 'Customer cancelled prescription and returned item',
          restockInventory: true,
          refundAmount: 5000,
        });

      expect(cancelRes.status).toBe(200);

      // Frame stock restored to 5
      const restoredFrame = await Frame.findById(frame._id);
      expect(restoredFrame.stockQuantity).toBe(5);

      // Lens stock restored to 8
      const restoredLens = await LensStock.findById(lens._id);
      expect(restoredLens.quantity).toBe(8);

      // Verify SALE RETURN logs
      const frameReturnLog = await StockLog.findOne({ shopId: shopA._id, productName: frame.name, type: 'SALE RETURN' });
      expect(frameReturnLog).toBeDefined();
      expect(frameReturnLog.quantityChanged).toBe(1);

      const lensReturnLog = await StockLog.findOne({ shopId: shopA._id, productName: lens.name, type: 'SALE RETURN' });
      expect(lensReturnLog).toBeDefined();
      expect(lensReturnLog.quantityChanged).toBe(1);
    });
  });
});
