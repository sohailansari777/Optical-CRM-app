import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import env from '../../src/config/env.js';

describe('Authentication & Session Management Workflow', () => {
  let app;

  beforeAll(async () => {
    await connectTestDatabase();
    app = createApp();
  });

  afterAll(async () => {
    await closeTestDatabase();
  });

  beforeEach(async () => {
    await clearTestDatabase();
    // Bootstrap initial owner
    await request(app).post('/api/v1/setup/owner').send({
      setupSecret: env.SETUP_SECRET,
      shop: {
        name: 'OptiVision Prime',
        phone: '+15551234567',
        currency: 'USD',
      },
      owner: {
        name: 'Dr. Sarah Connor',
        email: 'sarah@optivision.com',
        password: 'Password123!',
      },
    });
  });

  it('POST /api/v1/auth/login should authenticate with valid credentials', async () => {
    const res = await request(app).post('/api/v1/auth/login').send({
      email: 'sarah@optivision.com',
      password: 'Password123!',
    });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.accessToken).toBeDefined();
    expect(res.body.data.refreshToken).toBeDefined();
    expect(res.body.data.user.email).toBe('sarah@optivision.com');
    expect(res.body.data.user.role).toBe('owner');
    expect(res.body.data.shop.name).toBe('OptiVision Prime');
  });

  it('POST /api/v1/auth/login should return 401 for wrong password without leaking account existence', async () => {
    const res = await request(app).post('/api/v1/auth/login').send({
      email: 'sarah@optivision.com',
      password: 'WrongPassword999!',
    });

    expect(res.status).toBe(401);
    expect(res.body.success).toBe(false);
    expect(res.body.error.code).toBe('INVALID_CREDENTIALS');
  });

  it('GET /api/v1/auth/me should return authenticated user profile when Bearer token is provided', async () => {
    // 1. Login
    const loginRes = await request(app).post('/api/v1/auth/login').send({
      email: 'sarah@optivision.com',
      password: 'Password123!',
    });

    const token = loginRes.body.data.accessToken;

    // 2. Access /me
    const meRes = await request(app)
      .get('/api/v1/auth/me')
      .set('Authorization', `Bearer ${token}`);

    expect(meRes.status).toBe(200);
    expect(meRes.body.success).toBe(true);
    expect(meRes.body.data.user.email).toBe('sarah@optivision.com');
    expect(meRes.body.data.shop.name).toBe('OptiVision Prime');
  });

  it('GET /api/v1/auth/me should reject request when Authorization header is missing', async () => {
    const res = await request(app).get('/api/v1/auth/me');

    expect(res.status).toBe(401);
    expect(res.body.success).toBe(false);
    expect(res.body.error.code).toBe('TOKEN_MISSING');
  });

  it('POST /api/v1/auth/refresh should rotate refresh token and issue new access token', async () => {
    // 1. Login to obtain tokens
    const loginRes = await request(app).post('/api/v1/auth/login').send({
      email: 'sarah@optivision.com',
      password: 'Password123!',
    });

    const oldRefreshToken = loginRes.body.data.refreshToken;

    // 2. Perform token refresh
    const refreshRes = await request(app).post('/api/v1/auth/refresh').send({
      refreshToken: oldRefreshToken,
    });

    expect(refreshRes.status).toBe(200);
    expect(refreshRes.body.success).toBe(true);
    expect(refreshRes.body.data.accessToken).toBeDefined();
    expect(refreshRes.body.data.refreshToken).toBeDefined();
    expect(refreshRes.body.data.refreshToken).not.toBe(oldRefreshToken);

    // 3. Attempting to reuse the OLD refresh token should trigger Token Reuse Detection
    const reuseRes = await request(app).post('/api/v1/auth/refresh').send({
      refreshToken: oldRefreshToken,
    });

    expect(reuseRes.status).toBe(401);
    expect(reuseRes.body.success).toBe(false);
    expect(reuseRes.body.error.code).toBe('TOKEN_REUSE_DETECTED');
  });

  it('POST /api/v1/auth/logout should revoke active refresh session', async () => {
    const loginRes = await request(app).post('/api/v1/auth/login').send({
      email: 'sarah@optivision.com',
      password: 'Password123!',
    });

    const refreshToken = loginRes.body.data.refreshToken;

    const logoutRes = await request(app).post('/api/v1/auth/logout').send({
      refreshToken,
    });

    expect(logoutRes.status).toBe(200);
    expect(logoutRes.body.success).toBe(true);

    // After logout, refreshing with this token should be rejected
    const refreshRes = await request(app).post('/api/v1/auth/refresh').send({
      refreshToken,
    });

    expect(refreshRes.status).toBe(401);
  });

  it('POST /api/v1/auth/register should create a new shop and owner account', async () => {
    const res = await request(app).post('/api/v1/auth/register').send({
      fullName: 'Alex Morgan',
      shopName: 'Metro Optics',
      email: 'alex@metrooptics.com',
      mobile: '+15559876543',
      password: 'SecurePass987!',
    });

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data.accessToken).toBeDefined();
    expect(res.body.data.refreshToken).toBeDefined();
    expect(res.body.data.user.email).toBe('alex@metrooptics.com');
    expect(res.body.data.user.role).toBe('owner');
    expect(res.body.data.shop.name).toBe('Metro Optics');
  });

  it('POST /api/v1/auth/register should reject duplicate email', async () => {
    const res = await request(app).post('/api/v1/auth/register').send({
      fullName: 'Duplicate Sarah',
      shopName: 'Another Vision',
      email: 'sarah@optivision.com', // Already registered in beforeEach
      password: 'AnotherPassword123!',
    });

    expect(res.status).toBe(409);
    expect(res.body.success).toBe(false);
    expect(res.body.error.code).toBe('EMAIL_EXISTS');
  });

  it('POST /api/v1/auth/register should reject invalid inputs with 400', async () => {
    const res = await request(app).post('/api/v1/auth/register').send({
      fullName: 'A', // Too short
      shopName: '', // Required
      email: 'invalid-email',
      password: '123', // Too short
    });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
  });
});
