import { describe, it, expect, beforeAll, afterAll, beforeEach, afterEach } from 'vitest';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import env from '../../src/config/env.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { Frame } from '../../src/modules/inventory/frame.model.js';
import { Customer } from '../../src/modules/customers/customer.model.js';
import { Order } from '../../src/modules/orders/order.model.js';
import { decryptSecret, encryptSecret, maskApiKey } from '../../src/utils/secret-cipher.js';

describe('AI Assistant (Gemini Free Tier & Shop Key Settings)', () => {
  let app;
  let ownerToken;
  let staffToken;
  let shopId;
  let originalFetch;
  let originalEnvGeminiKey;

  beforeAll(async () => {
    await connectTestDatabase();
    app = createApp();
  });

  afterAll(async () => {
    await closeTestDatabase();
  });

  beforeEach(async () => {
    await clearTestDatabase();
    originalFetch = globalThis.fetch;
    originalEnvGeminiKey = env.GEMINI_API_KEY;
    env.GEMINI_API_KEY = '';

    await request(app).post('/api/v1/setup/owner').send({
      setupSecret: env.SETUP_SECRET,
      shop: { name: 'Bright Optics', phone: '9876543210', currency: 'INR' },
      owner: { name: 'Sohail Owner', email: 'owner@brightoptics.com', password: 'Password123!' },
    });

    const ownerLogin = await request(app).post('/api/v1/auth/login').send({
      email: 'owner@brightoptics.com',
      password: 'Password123!',
    });
    ownerToken = ownerLogin.body.data.accessToken;
    shopId = ownerLogin.body.data.shop.id;

    await request(app)
      .post('/api/v1/users')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        name: 'Vikram Staff',
        email: 'staff@brightoptics.com',
        password: 'Password123!',
        role: 'staff',
      });

    const staffLogin = await request(app).post('/api/v1/auth/login').send({
      email: 'staff@brightoptics.com',
      password: 'Password123!',
    });
    staffToken = staffLogin.body.data.accessToken;

    // Seed sample live shop data
    const customer = await Customer.create({
      shopId,
      name: 'Rajesh Sharma',
      phone: '9811122233',
      totalOrdersCount: 1,
      totalSpent: 4500,
      prescription: { sphRight: '-2.50', cylRight: '-0.50', axisRight: '90', sphLeft: '-2.00' },
    });
    await Frame.create({
      shopId,
      name: 'Aviator Classic',
      brand: 'RayBan',
      sku: 'RB-3025',
      purchasePrice: 2000,
      sellingPrice: 4500,
      stockQuantity: 2,
      minStockAlert: 5,
    });
    await Order.create({
      shopId,
      invoiceNumber: 'INV-2026-0001',
      customerId: customer._id,
      customerName: 'Rajesh Sharma',
      customerPhone: '9811122233',
      subtotal: 4500,
      total: 4500,
      paidAmount: 1500,
      remainingAmount: 3000,
      paymentStatus: 'partial',
      status: 'confirmed',
      orderDate: new Date(),
    });
  });

  afterEach(() => {
    globalThis.fetch = originalFetch;
    env.GEMINI_API_KEY = originalEnvGeminiKey;
  });

  it('Encrypts/decrypts and masks API keys safely', () => {
    const raw = 'AIzaSyTestSecretKey1234567890';
    const encrypted = encryptSecret(raw);
    expect(encrypted).not.toContain(raw);
    expect(decryptSecret(encrypted)).toBe(raw);
    expect(maskApiKey(raw)).toBe('AIza...7890');
  });

  it('Returns AI_NOT_CONFIGURED when neither shop key nor .env key is set', async () => {
    const cfg = await request(app)
      .get('/api/v1/ai/config')
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(cfg.status).toBe(200);
    expect(cfg.body.data.configured).toBe(false);
    expect(cfg.body.data.source).toBe('none');

    const chatRes = await request(app)
      .post('/api/v1/ai/chat')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ message: 'Aaj ki sales kitni hai?' });
    expect(chatRes.status).toBe(400);
    expect(chatRes.body.error.code).toBe('AI_NOT_CONFIGURED');
  });

  it('Owner saves encrypted Gemini key; Staff cannot modify config; never exposes plaintext key', async () => {
    const staffAttempt = await request(app)
      .put('/api/v1/ai/config')
      .set('Authorization', `Bearer ${staffToken}`)
      .send({ apiKey: 'AIzaSyStaffShouldFail9999' });
    expect(staffAttempt.status).toBe(403);

    const saveRes = await request(app)
      .put('/api/v1/ai/config')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ apiKey: 'AIzaSyOwnerCustomKey5678', model: 'gemini-2.5-flash-lite' });

    expect(saveRes.status).toBe(200);
    expect(saveRes.body.data.configured).toBe(true);
    expect(saveRes.body.data.source).toBe('shop');
    expect(saveRes.body.data.model).toBe('gemini-2.5-flash-lite');
    expect(saveRes.body.data.maskedKey).toBe('AIza...5678');
    expect(JSON.stringify(saveRes.body)).not.toContain('AIzaSyOwnerCustomKey5678');

    // Stored encrypted in DB, omitted by default Shop JSON
    const dbShop = await Shop.findById(shopId).select('+aiConfig.geminiApiKeyEncrypted');
    expect(dbShop.aiConfig.geminiApiKeyEncrypted).not.toContain('AIzaSyOwnerCustomKey5678');
    expect(JSON.stringify(dbShop.toJSON())).not.toContain('geminiApiKeyEncrypted');
  });

  it('Builds compact low-token live context, enforces staff financial privacy, and falls back to .env key', async () => {
    env.GEMINI_API_KEY = 'AIzaSyEnvFallbackKey1111';
    const capturedCalls = [];

    globalThis.fetch = async (url, init) => {
      capturedCalls.push({ url, init });
      return {
        ok: true,
        status: 200,
        json: async () => ({
          candidates: [
            {
              content: {
                parts: [{ text: 'Rajesh Sharma has ₹3,000 pending due on INV-2026-0001.' }],
              },
            },
          ],
          usageMetadata: {
            promptTokenCount: 142,
            candidatesTokenCount: 18,
            totalTokenCount: 160,
          },
        }),
      };
    };

    // 1. Owner chat sees due total, low stock, and Rajesh prescription
    const ownerChat = await request(app)
      .post('/api/v1/ai/chat')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ message: 'Pending dues aur low stock frame Rajesh ka batao' });

    expect(ownerChat.status).toBe(200);
    expect(ownerChat.body.data.source).toBe('env');
    expect(ownerChat.body.data.usage.totalTokens).toBe(160);
    expect(ownerChat.body.data.contextTags).toContain('dues');
    expect(ownerChat.body.data.contextTags).toContain('stock');
    expect(ownerChat.body.data.contextTags).toContain('customers');

    const ownerBody = JSON.parse(capturedCalls[0].init.body);
    const ownerSys = ownerBody.system_instruction.parts[0].text;
    expect(capturedCalls[0].init.headers['x-goog-api-key']).toBe('AIzaSyEnvFallbackKey1111');
    expect(ownerSys).toContain('due_total=');
    expect(ownerSys).toContain('INV-2026-0001');
    expect(ownerSys).toContain('RB-3025');
    expect(ownerSys).toContain('OD(-2.50/-0.50/90)');

    // 2. Staff chat must NOT leak financial totals (due_total / SALES_IST / TOP_DUES)
    const staffChat = await request(app)
      .post('/api/v1/ai/chat')
      .set('Authorization', `Bearer ${staffToken}`)
      .send({ message: 'Pending dues aur low stock frame batao' });

    expect(staffChat.status).toBe(200);
    const staffBody = JSON.parse(capturedCalls[1].init.body);
    const staffSys = staffBody.system_instruction.parts[0].text;
    expect(staffSys).not.toContain('due_total=');
    expect(staffSys).not.toContain('SALES_IST:');
    expect(staffSys).not.toContain('TOP_DUES:');
    expect(staffSys).toContain('RB-3025');
  });

  it('Deleting custom shop key falls back cleanly to GEMINI_API_KEY from .env', async () => {
    env.GEMINI_API_KEY = 'AIzaSyEnvFallbackKey9999';
    await request(app)
      .put('/api/v1/ai/config')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ apiKey: 'AIzaSyShopOverrideKey8888' });

    const beforeDelete = await request(app)
      .get('/api/v1/ai/config')
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(beforeDelete.body.data.source).toBe('shop');

    const delRes = await request(app)
      .delete('/api/v1/ai/config')
      .set('Authorization', `Bearer ${ownerToken}`);
    expect(delRes.status).toBe(200);
    expect(delRes.body.data.configured).toBe(true);
    expect(delRes.body.data.source).toBe('env');
    expect(delRes.body.data.maskedKey).toBe('AIza...9999');
  });
});
