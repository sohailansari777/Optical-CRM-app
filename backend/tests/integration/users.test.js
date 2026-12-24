import { describe, it, expect, beforeAll, afterAll, beforeEach, afterEach } from 'vitest';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import env from '../../src/config/env.js';
import { setMockMailSender } from '../../src/utils/mailer.js';
import { setMockMxResolver } from '../../src/utils/email-domain.js';

describe('User Management and Role Authorization', () => {
  let app;
  let ownerToken;
  let staffToken;

  beforeAll(async () => {
    await connectTestDatabase();
    app = createApp();
  });

  afterAll(async () => {
    setMockMailSender(null);
    setMockMxResolver(null);
    await closeTestDatabase();
  });

  afterEach(() => {
    setMockMailSender(null);
    setMockMxResolver(null);
  });

  beforeEach(async () => {
    await clearTestDatabase();

    // 1. Initial owner setup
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

    // 2. Owner login
    const ownerLogin = await request(app).post('/api/v1/auth/login').send({
      email: 'sarah@optivision.com',
      password: 'Password123!',
    });
    ownerToken = ownerLogin.body.data.accessToken;

    // 3. Create staff member
    await request(app)
      .post('/api/v1/users')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        name: 'John Staff',
        email: 'john.staff@optivision.com',
        password: 'Password123!',
        role: 'staff',
      });

    // 4. Staff login
    const staffLogin = await request(app).post('/api/v1/auth/login').send({
      email: 'john.staff@optivision.com',
      password: 'Password123!',
    });
    staffToken = staffLogin.body.data.accessToken;
  });



  it('Owner should successfully list all team members in their shop', async () => {
    const res = await request(app)
      .get('/api/v1/users')
      .set('Authorization', `Bearer ${ownerToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.length).toBe(2);
  });

  it('Staff role should be forbidden from creating team members', async () => {
    const res = await request(app)
      .post('/api/v1/users')
      .set('Authorization', `Bearer ${staffToken}`)
      .send({
        name: 'Another User',
        email: 'another@optivision.com',
        password: 'Password123!',
        role: 'staff',
      });

    expect(res.status).toBe(403);
    expect(res.body.success).toBe(false);
    expect(res.body.error.code).toBe('INSUFFICIENT_PERMISSIONS');
  });

  it('Should reject creating a user with a duplicate email', async () => {
    const res = await request(app)
      .post('/api/v1/users')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        name: 'Duplicate John',
        email: 'john.staff@optivision.com',
        password: 'Password123!',
        role: 'staff',
      });

    expect(res.status).toBe(409);
    expect(res.body.success).toBe(false);
    expect(res.body.error.code).toBe('EMAIL_EXISTS');
  });

  it('Owner should be able to update shop profile and settings', async () => {
    const res = await request(app)
      .patch('/api/v1/shops/current')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        name: 'OptiVision Prime - Updated',
        settings: {
          taxPercentage: 7.5,
          invoicePrefix: 'OPT-',
        },
      });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.name).toBe('OptiVision Prime - Updated');
    expect(res.body.data.settings.invoicePrefix).toBe('OPT-');
  });

  it('Staff role should be forbidden from updating shop settings', async () => {
    const res = await request(app)
      .patch('/api/v1/shops/current')
      .set('Authorization', `Bearer ${staffToken}`)
      .send({
        name: 'Unauthorized Rename',
      });

    expect(res.status).toBe(403);
    expect(res.body.success).toBe(false);
    expect(res.body.error.code).toBe('INSUFFICIENT_PERMISSIONS');
  });

  it('Owner creates Manager & Staff; Staff logs in via Email/Password and manages allowed sections; Owner can deactivate Staff', async () => {
    // 1. Owner creates Manager
    const mgrCreate = await request(app)
      .post('/api/v1/users')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        name: 'Asha Manager',
        email: 'asha.mgr@optivision.com',
        password: 'Manager123!',
        role: 'manager',
        mobile: '9876500011',
      });
    expect(mgrCreate.status).toBe(201);
    expect(mgrCreate.body.data.role).toBe('manager');

    // 2. Manager logs in with Email & Password
    const mgrLogin = await request(app).post('/api/v1/auth/login').send({
      email: 'asha.mgr@optivision.com',
      password: 'Manager123!',
    });
    expect(mgrLogin.status).toBe(200);
    const managerToken = mgrLogin.body.data.accessToken;
    expect(mgrLogin.body.data.user.role).toBe('manager');

    // 3. Manager creates another Staff member
    const staff2Create = await request(app)
      .post('/api/v1/users')
      .set('Authorization', `Bearer ${managerToken}`)
      .send({
        name: 'Vikram Desk Staff',
        email: 'vikram.staff@optivision.com',
        password: 'Staff123!',
        role: 'staff',
      });
    expect(staff2Create.status).toBe(201);
    const staff2Id = staff2Create.body.data.id;

    // 4. Manager cannot deactivate staff (owner-only route)
    const mgrToggleAttempt = await request(app)
      .patch(`/api/v1/users/${staff2Id}/status`)
      .set('Authorization', `Bearer ${managerToken}`)
      .send({ isActive: false });
    expect(mgrToggleAttempt.status).toBe(403);

    // 5. Staff logs in with Email & Password and manages customers + POS sales in Owner's shop
    const staff2Login = await request(app).post('/api/v1/auth/login').send({
      email: 'vikram.staff@optivision.com',
      password: 'Staff123!',
    });
    expect(staff2Login.status).toBe(200);
    const staff2Token = staff2Login.body.data.accessToken;
    expect(staff2Login.body.data.user.role).toBe('staff');

    const custRes = await request(app)
      .post('/api/v1/customers')
      .set('Authorization', `Bearer ${staff2Token}`)
      .send({
        name: 'Walk-in Patient',
        phone: '9876540001',
      });
    expect(custRes.status).toBe(201);

    const saleRes = await request(app)
      .post('/api/v1/sales')
      .set('Authorization', `Bearer ${staff2Token}`)
      .send({
        customerName: 'Walk-in Patient',
        customerPhone: '9876540001',
        totalCost: 2400,
        advancePaid: 1000,
        paymentMethod: 'upi',
      });
    expect(saleRes.status).toBe(201);
    const orderId = saleRes.body.data.order.id || saleRes.body.data.order._id;

    // Staff cannot cancel order (owner-only financial protection)
    const staffCancelAttempt = await request(app)
      .post(`/api/v1/sales/${orderId}/cancel`)
      .set('Authorization', `Bearer ${staff2Token}`)
      .send({ reason: 'Staff try' });
    expect(staffCancelAttempt.status).toBe(403);

    // 6. Owner deactivates Staff -> subsequent login is rejected
    const deactivateRes = await request(app)
      .patch(`/api/v1/users/${staff2Id}/status`)
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({ isActive: false });
    expect(deactivateRes.status).toBe(200);
    expect(deactivateRes.body.data.isActive).toBe(false);

    const blockedLogin = await request(app).post('/api/v1/auth/login').send({
      email: 'vikram.staff@optivision.com',
      password: 'Staff123!',
    });
    expect([401, 403]).toContain(blockedLogin.status);
  });

  it('Verifies prospective staff email via DNS MX check and 6-digit OTP before creating verified staff account', async () => {
    const sentEmails = [];
    setMockMailSender(async (payload) => {
      sentEmails.push(payload);
    });
    setMockMxResolver(async (domain) => domain === 'gmail.com' || domain === 'optivision.com');

    // 1. Typo/fake domain rejected by DNS MX check
    const badDomainRes = await request(app)
      .post('/api/v1/users/send-email-otp')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        email: 'staff@gmial.invalid',
        name: 'Typo Staff',
      });
    expect(badDomainRes.status).toBe(400);
    expect(badDomainRes.body.error.code).toBe('INVALID_EMAIL_DOMAIN');
    expect(sentEmails.length).toBe(0);

    // 2. Valid domain receives 6-digit OTP via mailer
    const sendOtpRes = await request(app)
      .post('/api/v1/users/send-email-otp')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        email: 'real.staff@gmail.com',
        name: 'Rajesh Staff',
      });
    expect(sendOtpRes.status).toBe(200);
    expect(sendOtpRes.body.data.delivered).toBe(true);
    expect(sentEmails.length).toBe(1);
    const otp = sentEmails[0].otp;
    expect(otp).toMatch(/^\d{6}$/);

    // 3. Wrong OTP rejected
    const wrongOtpRes = await request(app)
      .post('/api/v1/users/verify-email-otp')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        email: 'real.staff@gmail.com',
        otp: otp === '000000' ? '111111' : '000000',
      });
    expect(wrongOtpRes.status).toBe(400);
    expect(wrongOtpRes.body.error.code).toBe('INVALID_EMAIL_OTP');

    // 4. Correct OTP returns verificationToken
    const verifyRes = await request(app)
      .post('/api/v1/users/verify-email-otp')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        email: 'real.staff@gmail.com',
        otp,
      });
    expect(verifyRes.status).toBe(200);
    expect(verifyRes.body.data.verified).toBe(true);
    const token = verifyRes.body.data.verificationToken;
    expect(token).toBeTruthy();

    // 5. Email swap after verification is rejected
    const swappedRes = await request(app)
      .post('/api/v1/users')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        name: 'Rajesh Staff',
        email: 'other.person@gmail.com',
        password: 'Password123!',
        role: 'staff',
        emailVerificationToken: token,
      });
    expect(swappedRes.status).toBe(400);
    expect(swappedRes.body.error.code).toBe('INVALID_EMAIL_VERIFICATION');

    // 6. Creating account with matching verified email succeeds with emailVerified=true
    const createRes = await request(app)
      .post('/api/v1/users')
      .set('Authorization', `Bearer ${ownerToken}`)
      .send({
        name: 'Rajesh Staff',
        email: 'real.staff@gmail.com',
        password: 'Password123!',
        role: 'staff',
        emailVerificationToken: token,
      });
    expect(createRes.status).toBe(201);
    expect(createRes.body.data.emailVerified).toBe(true);
  });

  it('Delivers staff verification OTP through Resend HTTP API when RESEND_API_KEY is configured', async () => {
    setMockMxResolver(async () => true);
    const originalApiKey = env.RESEND_API_KEY;
    const originalFrom = env.RESEND_FROM;
    const originalFetch = globalThis.fetch;
    const resendRequests = [];

    env.RESEND_API_KEY = 're_test_key_12345';
    env.RESEND_FROM = 'OptiManager <noreply@optivision.com>';
    globalThis.fetch = async (url, init) => {
      resendRequests.push({ url, init });
      return {
        ok: true,
        status: 200,
        json: async () => ({ id: 'email_resend_123' }),
      };
    };

    try {
      const sendRes = await request(app)
        .post('/api/v1/users/send-email-otp')
        .set('Authorization', `Bearer ${ownerToken}`)
        .send({
          email: 'resend.staff@optivision.com',
          name: 'Resend Staff',
        });

      expect(sendRes.status).toBe(200);
      expect(sendRes.body.data.delivered).toBe(true);
      expect(sendRes.body.data.mode).toBe('resend');
      expect(resendRequests.length).toBe(1);
      expect(resendRequests[0].url).toBe('https://api.resend.com/emails');
      expect(resendRequests[0].init.headers.Authorization).toBe('Bearer re_test_key_12345');

      const body = JSON.parse(resendRequests[0].init.body);
      expect(body.from).toBe('OptiManager <noreply@optivision.com>');
      expect(body.to).toEqual(['resend.staff@optivision.com']);
      const otpMatch = body.subject.match(/^(\d{6})/);
      expect(otpMatch).toBeTruthy();

      const verifyRes = await request(app)
        .post('/api/v1/users/verify-email-otp')
        .set('Authorization', `Bearer ${ownerToken}`)
        .send({
          email: 'resend.staff@optivision.com',
          otp: otpMatch[1],
        });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.body.data.verified).toBe(true);
    } finally {
      env.RESEND_API_KEY = originalApiKey;
      env.RESEND_FROM = originalFrom;
      globalThis.fetch = originalFetch;
    }
  });

  it('Delivers staff verification OTP through Brevo HTTP API when BREVO_API_KEY is configured', async () => {
    setMockMxResolver(async () => true);
    const originalBrevoKey = env.BREVO_API_KEY;
    const originalBrevoFrom = env.BREVO_FROM;
    const originalFetch = globalThis.fetch;
    const brevoRequests = [];

    env.BREVO_API_KEY = 'xkeysib-test-key-12345';
    env.BREVO_FROM = 'OptiManager <owner@optivision.com>';
    globalThis.fetch = async (url, init) => {
      brevoRequests.push({ url, init });
      return {
        ok: true,
        status: 201,
        json: async () => ({ messageId: '<msg_brevo_123>' }),
      };
    };

    try {
      const sendRes = await request(app)
        .post('/api/v1/users/send-email-otp')
        .set('Authorization', `Bearer ${ownerToken}`)
        .send({
          email: 'brevo.staff@optivision.com',
          name: 'Brevo Staff',
        });

      expect(sendRes.status).toBe(200);
      expect(sendRes.body.data.delivered).toBe(true);
      expect(sendRes.body.data.mode).toBe('brevo');
      expect(brevoRequests.length).toBe(1);
      expect(brevoRequests[0].url).toBe('https://api.brevo.com/v3/smtp/email');
      expect(brevoRequests[0].init.headers['api-key']).toBe('xkeysib-test-key-12345');

      const body = JSON.parse(brevoRequests[0].init.body);
      expect(body.sender).toEqual({ name: 'OptiManager', email: 'owner@optivision.com' });
      expect(body.to).toEqual([{ email: 'brevo.staff@optivision.com', name: 'Brevo Staff' }]);
      const otpMatch = body.subject.match(/^(\d{6})/);
      expect(otpMatch).toBeTruthy();

      const verifyRes = await request(app)
        .post('/api/v1/users/verify-email-otp')
        .set('Authorization', `Bearer ${ownerToken}`)
        .send({
          email: 'brevo.staff@optivision.com',
          otp: otpMatch[1],
        });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.body.data.verified).toBe(true);
    } finally {
      env.BREVO_API_KEY = originalBrevoKey;
      env.BREVO_FROM = originalBrevoFrom;
      globalThis.fetch = originalFetch;
    }
  });
});
