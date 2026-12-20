import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { User } from '../../src/modules/users/user.model.js';
import env from '../../src/config/env.js';

describe('Initial Owner Setup Workflow', () => {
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
  });

  it('GET /api/v1/setup/status should report isInitialized: false when fresh', async () => {
    const res = await request(app).get('/api/v1/setup/status');

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.isInitialized).toBe(false);
  });

  it('POST /api/v1/setup/owner should reject invalid setup secret', async () => {
    const res = await request(app).post('/api/v1/setup/owner').send({
      setupSecret: 'wrong_secret_1234567890_abcdef',
      shop: {
        name: 'Vision Care Clinic',
        phone: '+1234567890',
        currency: 'USD',
      },
      owner: {
        name: 'Dr. John Doe',
        email: 'john@visioncare.com',
        password: 'Password123!',
      },
    });

    expect(res.status).toBe(403);
    expect(res.body.success).toBe(false);
    expect(res.body.error.code).toBe('INVALID_SETUP_SECRET');
  });

  it('POST /api/v1/setup/owner should successfully initialize shop and owner with correct secret', async () => {
    const res = await request(app).post('/api/v1/setup/owner').send({
      setupSecret: env.SETUP_SECRET,
      shop: {
        name: 'Vision Care Clinic',
        phone: '+1234567890',
        currency: 'USD',
      },
      owner: {
        name: 'Dr. John Doe',
        email: 'john@visioncare.com',
        password: 'Password123!',
      },
    });

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data.shop.name).toBe('Vision Care Clinic');
    expect(res.body.data.owner.email).toBe('john@visioncare.com');
    expect(res.body.data.owner.role).toBe('owner');
    expect(res.body.data.owner.passwordHash).toBeUndefined();

    // Verify in database that password is Argon2id hashed
    const userInDb = await User.findOne({ email: 'john@visioncare.com' });
    expect(userInDb).toBeDefined();
    expect(userInDb.passwordHash.startsWith('$argon2id$')).toBe(true);
    expect(userInDb.passwordHash).not.toContain('Password123!');
  });

  it('POST /api/v1/setup/owner should prevent secondary setup attempt once initialized', async () => {
    // 1. First setup
    await request(app).post('/api/v1/setup/owner').send({
      setupSecret: env.SETUP_SECRET,
      shop: {
        name: 'Vision Care Clinic',
        phone: '+1234567890',
        currency: 'USD',
      },
      owner: {
        name: 'Dr. John Doe',
        email: 'john@visioncare.com',
        password: 'Password123!',
      },
    });

    // 2. Second setup attempt must fail with 409 Conflict
    const secondRes = await request(app).post('/api/v1/setup/owner').send({
      setupSecret: env.SETUP_SECRET,
      shop: {
        name: 'Second Shop Attempt',
        phone: '+9876543210',
      },
      owner: {
        name: 'Intruder',
        email: 'intruder@example.com',
        password: 'Password123!',
      },
    });

    expect(secondRes.status).toBe(409);
    expect(secondRes.body.success).toBe(false);
    expect(secondRes.body.error.code).toBe('ALREADY_INITIALIZED');

    // 3. Status should now report isInitialized: true
    const statusRes = await request(app).get('/api/v1/setup/status');
    expect(statusRes.body.data.isInitialized).toBe(true);
  });
});
