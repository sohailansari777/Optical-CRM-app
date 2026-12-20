import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import path from 'node:path';
import fs from 'node:fs';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { User } from '../../src/modules/users/user.model.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { generateAccessToken } from '../../src/utils/token.js';

describe('Shop Global Branding & Logo Management Integration Tests', () => {
  let app;
  let shopA;
  let shopB;
  let ownerA;
  let staffA;
  let ownerB;
  let ownerAToken;
  let staffAToken;
  let ownerBToken;

  beforeAll(async () => {
    await connectTestDatabase();
    app = createApp();
  });

  afterAll(async () => {
    await closeTestDatabase();
  });

  beforeEach(async () => {
    await clearTestDatabase();

    // Create Shop A
    shopA = await Shop.create({
      name: 'Bright Vision Optics',
      phone: '+91 9876543210',
      email: 'owner@brightvision.com',
      address: '123 MG Road, Bangalore',
    });

    // Create Owner A
    ownerA = await User.create({
      name: 'Sohail Khan',
      email: 'owner@brightvision.com',
      passwordHash: 'dummy_hash',
      role: 'owner',
      shopId: shopA._id,
    });
    ownerAToken = generateAccessToken({ userId: ownerA._id, shopId: shopA._id, role: 'owner' });

    // Create Staff A
    staffA = await User.create({
      name: 'Rahim Staff',
      email: 'staff@brightvision.com',
      passwordHash: 'dummy_hash',
      role: 'staff',
      shopId: shopA._id,
    });
    staffAToken = generateAccessToken({ userId: staffA._id, shopId: shopA._id, role: 'staff' });

    // Create Shop B
    shopB = await Shop.create({
      name: 'Apex Eye Care',
      phone: '+91 9876543219',
      email: 'owner@apexeyecare.com',
      address: '456 Residency Road, Mumbai',
    });

    // Create Owner B
    ownerB = await User.create({
      name: 'Amina Patel',
      email: 'owner@apexeyecare.com',
      passwordHash: 'dummy_hash',
      role: 'owner',
      shopId: shopB._id,
    });
    ownerBToken = generateAccessToken({ userId: ownerB._id, shopId: shopB._id, role: 'owner' });
  });

  const sample1x1PngBase64 =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

  it('1. Owner can upload a valid PNG logo via base64 JSON payload and verify MongoDB persistence', async () => {
    const res = await request(app)
      .post('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${ownerAToken}`)
      .send({ image: sample1x1PngBase64 });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.logoUrl).toMatch(/^\/uploads\/logos\/logo-/);

    // Verify persisted in MongoDB
    const persisted = await Shop.findById(shopA._id);
    expect(persisted.logoUrl).toBe(res.body.data.logoUrl);

    // Verify it is served statically by Express
    const staticRes = await request(app).get(res.body.data.logoUrl);
    expect(staticRes.status).toBe(200);
    expect(staticRes.headers['content-type']).toMatch(/image\/png/);
  });

  it('2. Owner can upload a logo via multipart/form-data file upload', async () => {
    const fakePngBuffer = Buffer.from([
      0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44, 0x52,
      0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1f, 0x15, 0xc4,
      0x89, 0x00, 0x00, 0x00, 0x0a, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0d, 0x0a, 0x2d, 0xb4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4e, 0x44, 0xae,
      0x42, 0x60, 0x82,
    ]);

    const res = await request(app)
      .post('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${ownerAToken}`)
      .attach('logo', fakePngBuffer, 'shop_logo.png');

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.logoUrl).toMatch(/\.png$/);
  });

  it('3. Replaces previous logo with a new one and deletes old file on disk (cache busting timestamp)', async () => {
    // 1st upload
    const res1 = await request(app)
      .post('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${ownerAToken}`)
      .send({ image: sample1x1PngBase64 });
    const firstLogoUrl = res1.body.data.logoUrl;

    // Small delay to ensure timestamp differs
    await new Promise((r) => setTimeout(r, 10));

    // 2nd upload (replace)
    const res2 = await request(app)
      .post('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${ownerAToken}`)
      .send({ image: sample1x1PngBase64 });
    const secondLogoUrl = res2.body.data.logoUrl;

    expect(secondLogoUrl).not.toBe(firstLogoUrl);

    // Old file should no longer exist on disk
    const oldFileName = path.basename(firstLogoUrl);
    const oldFilePath = path.resolve('src/public/uploads/logos', oldFileName);
    expect(fs.existsSync(oldFilePath)).toBe(false);

    // New file should exist
    const newFileName = path.basename(secondLogoUrl);
    const newFilePath = path.resolve('src/public/uploads/logos', newFileName);
    expect(fs.existsSync(newFilePath)).toBe(true);
  });

  it('4. Owner can remove their shop logo', async () => {
    // Upload first
    await request(app)
      .post('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${ownerAToken}`)
      .send({ image: sample1x1PngBase64 });

    // Now delete
    const delRes = await request(app)
      .delete('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${ownerAToken}`);

    expect(delRes.status).toBe(200);
    expect(delRes.body.data.logoUrl).toBe('');

    const shop = await Shop.findById(shopA._id);
    expect(shop.logoUrl).toBe('');
  });

  it('5. Staff role is forbidden from uploading, replacing, or deleting shop logo', async () => {
    const postRes = await request(app)
      .post('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${staffAToken}`)
      .send({ image: sample1x1PngBase64 });

    expect(postRes.status).toBe(403);

    const delRes = await request(app)
      .delete('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${staffAToken}`);

    expect(delRes.status).toBe(403);
  });

  it('6. Multi-shop isolation: Shop A and Shop B have completely isolated logos', async () => {
    // Shop A uploads logo
    const resA = await request(app)
      .post('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${ownerAToken}`)
      .send({ image: sample1x1PngBase64 });

    expect(resA.status).toBe(200);
    const shopALogo = resA.body.data.logoUrl;

    // Check Shop B profile
    const resBProfile = await request(app)
      .get('/api/v1/shops/current')
      .set('Authorization', `Bearer ${ownerBToken}`);

    expect(resBProfile.status).toBe(200);
    expect(resBProfile.body.data.logoUrl).toBe(''); // Shop B has not uploaded a logo

    // Shop B uploads its own logo
    const resB = await request(app)
      .post('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${ownerBToken}`)
      .send({ image: sample1x1PngBase64 });

    expect(resB.status).toBe(200);
    const shopBLogo = resB.body.data.logoUrl;

    // Logos are different files and tied to respective shop IDs
    expect(shopALogo).toContain(shopA._id.toString());
    expect(shopBLogo).toContain(shopB._id.toString());
    expect(shopALogo).not.toBe(shopBLogo);

    // Shop B deleting its logo does NOT affect Shop A
    await request(app)
      .delete('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${ownerBToken}`);

    const verifyShopA = await Shop.findById(shopA._id);
    expect(verifyShopA.logoUrl).toBe(shopALogo);
  });

  it('7. Rejects unsupported file formats (e.g., SVG, PDF, EXE)', async () => {
    const res = await request(app)
      .post('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${ownerAToken}`)
      .send({ image: 'data:image/svg+xml;base64,PHN2Zz48L3N2Zz4=' });

    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('INVALID_LOGO_FORMAT');
  });

  it('8. Rejects logo exceeding 1 MB limit', async () => {
    // Generate buffer > 1MB (1,048,577 bytes)
    const largeBuffer = Buffer.alloc(1024 * 1024 + 10, 0xff);
    const largeBase64 = `data:image/png;base64,${largeBuffer.toString('base64')}`;

    const res = await request(app)
      .post('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${ownerAToken}`)
      .send({ image: largeBase64 });

    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('LOGO_SIZE_EXCEEDED');
  });

  it('9. GET /api/v1/auth/me returns saved logoUrl', async () => {
    await request(app)
      .post('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${ownerAToken}`)
      .send({ image: sample1x1PngBase64 });

    const meRes = await request(app)
      .get('/api/v1/auth/me')
      .set('Authorization', `Bearer ${ownerAToken}`);

    expect(meRes.status).toBe(200);
    expect(meRes.body.data.shop.logoUrl).toMatch(/^\/uploads\/logos\/logo-/);
  });

  it('10. GET /api/v1/shops/public-branding returns shop branding without authentication', async () => {
    // Before logo upload, returns default / empty
    const initialRes = await request(app).get('/api/v1/shops/public-branding');
    expect(initialRes.status).toBe(200);
    expect(initialRes.body.success).toBe(true);

    // After uploading logo for shop A
    await request(app)
      .post('/api/v1/shops/current/logo')
      .set('Authorization', `Bearer ${ownerAToken}`)
      .send({ image: sample1x1PngBase64 });

    const publicRes = await request(app).get('/api/v1/shops/public-branding');
    expect(publicRes.status).toBe(200);
    expect(publicRes.body.success).toBe(true);
    expect(publicRes.body.data.shopName).toBe('Bright Vision Optics');
    expect(publicRes.body.data.logoUrl).toMatch(/^\/uploads\/logos\/logo-/);
    expect(publicRes.body.data.hasCustomLogo).toBe(true);
  });
});
