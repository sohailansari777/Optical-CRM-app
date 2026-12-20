import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import request from 'supertest';
import { createApp } from '../../src/app.js';
import { connectTestDatabase, clearTestDatabase, closeTestDatabase } from '../setup.js';
import { User } from '../../src/modules/users/user.model.js';
import { Shop } from '../../src/modules/shops/shop.model.js';
import { Session } from '../../src/modules/sessions/session.model.js';
import { setMockGoogleVerifier } from '../../src/config/google-oauth.js';
import { setMockTurnstileVerifier } from '../../src/middlewares/verify-turnstile.js';
import { setMockMailSender } from '../../src/utils/mailer.js';
import { AppError } from '../../src/utils/app-error.js';
import env from '../../src/config/env.js';

describe('Cloudflare Turnstile, Direct Google OAuth & Forgot Password Flows', () => {
  let app;

  beforeAll(async () => {
    await connectTestDatabase();
    app = createApp();
  });

  afterAll(async () => {
    setMockGoogleVerifier(null);
    setMockTurnstileVerifier(null);
    setMockMailSender(null);
    await closeTestDatabase();
  });

  beforeEach(async () => {
    await clearTestDatabase();
    setMockGoogleVerifier(null);
    setMockTurnstileVerifier(null);
    setMockMailSender(null);
  });

  describe('Direct Free Google OAuth (POST /api/v1/auth/google)', () => {
    it('auto-registers a new shop owner via Google OAuth without Firebase', async () => {
      setMockGoogleVerifier(() => ({
        googleId: 'google_sub_1001',
        email: 'optical.owner@gmail.com',
        emailVerified: true,
        name: 'Ayesha Khan',
        photoUrl: 'https://lh3.googleusercontent.com/avatar.png',
      }));

      const res = await request(app)
        .post('/api/v1/auth/google')
        .send({ accessToken: 'valid_google_access_token' });

      expect(res.status).toBe(200);
      expect(res.body.success).toBe(true);
      expect(res.body.data.accessToken).toBeDefined();
      expect(res.body.data.refreshToken).toBeDefined();
      expect(res.body.data.user.email).toBe('optical.owner@gmail.com');
      expect(res.body.data.user.role).toBe('owner');
      expect(res.body.data.shop.name).toBe("Ayesha Khan's Optical Shop");

      const user = await User.findOne({ email: 'optical.owner@gmail.com' });
      expect(user).not.toBeNull();
      expect(user.googleId).toBe('google_sub_1001');
      expect(user.passwordHash).toBeNull();
    });

    it('links googleId to an existing email/password account without creating duplicates', async () => {
      await request(app).post('/api/v1/auth/register').send({
        fullName: 'Existing Owner',
        shopName: 'Vision Care',
        email: 'owner@visioncare.in',
        password: 'Password@123',
      });

      setMockGoogleVerifier(() => ({
        googleId: 'google_sub_2002',
        email: 'owner@visioncare.in',
        emailVerified: true,
        name: 'Existing Owner',
        photoUrl: '',
      }));

      const res = await request(app)
        .post('/api/v1/auth/google')
        .send({ idToken: 'valid_google_id_token' });

      expect(res.status).toBe(200);
      const users = await User.find({ email: 'owner@visioncare.in' });
      const shops = await Shop.find({});
      expect(users).toHaveLength(1);
      expect(shops).toHaveLength(1);
      expect(users[0].googleId).toBe('google_sub_2002');
    });

    it('rejects invalid Google tokens with 401', async () => {
      setMockGoogleVerifier(() => {
        throw AppError.unauthorized('Invalid Google token', 'INVALID_GOOGLE_TOKEN');
      });

      const res = await request(app)
        .post('/api/v1/auth/google')
        .send({ idToken: 'bad_token' });

      expect(res.status).toBe(401);
      expect(res.body.error.code).toBe('INVALID_GOOGLE_TOKEN');
    });
  });

  describe('Cloudflare Turnstile Protection', () => {
    it('blocks auth request when Turnstile fails and allows when Turnstile passes', async () => {
      setMockTurnstileVerifier((token) => {
        if (!token) {
          throw AppError.badRequest('Security verification required', 'TURNSTILE_TOKEN_MISSING');
        }
        if (token !== 'valid_cf_token') {
          throw AppError.forbidden('Human verification failed', 'TURNSTILE_FAILED');
        }
        return { success: true };
      });

      const missingRes = await request(app).post('/api/v1/auth/forgot-password').send({
        email: 'nobody@example.com',
      });
      expect(missingRes.status).toBe(400);
      expect(missingRes.body.error.code).toBe('TURNSTILE_TOKEN_MISSING');

      const badRes = await request(app).post('/api/v1/auth/forgot-password').send({
        email: 'nobody@example.com',
        cfTurnstileToken: 'wrong_cf_token',
      });
      expect(badRes.status).toBe(403);
      expect(badRes.body.error.code).toBe('TURNSTILE_FAILED');

      const okRes = await request(app).post('/api/v1/auth/forgot-password').send({
        email: 'nobody@example.com',
        cfTurnstileToken: 'valid_cf_token',
      });
      expect(okRes.status).toBe(200);
    });

    it('allows pre-verified requests from Cloudflare Auth Worker with shared secret', async () => {
      const prevSecret = env.CLOUDFLARE_WORKER_SHARED_SECRET;
      env.CLOUDFLARE_WORKER_SHARED_SECRET = 'cf_worker_shared_secret_test_123456';
      setMockTurnstileVerifier(() => {
        throw AppError.badRequest('Should not run when worker secret matches', 'TURNSTILE_TOKEN_MISSING');
      });

      try {
        const res = await request(app)
          .post('/api/v1/auth/forgot-password')
          .set('x-cloudflare-worker-secret', 'cf_worker_shared_secret_test_123456')
          .send({ email: 'nobody@example.com' });

        expect(res.status).toBe(200);
      } finally {
        env.CLOUDFLARE_WORKER_SHARED_SECRET = prevSecret;
      }
    });
  });

  describe('Forgot Password & OTP Reset Flow (Gmail SMTP)', () => {
    it('sends OTP, verifies OTP, resets password, and revokes existing sessions', async () => {
      const registerRes = await request(app).post('/api/v1/auth/register').send({
        fullName: 'Rohan Verma',
        shopName: 'Verma Optics',
        email: 'rohan@vermaoptics.in',
        password: 'OldPassword@123',
      });
      expect(registerRes.status).toBe(201);
      const oldRefreshToken = registerRes.body.data.refreshToken;

      let capturedOtp = null;
      let capturedRecipient = null;
      setMockMailSender(async ({ to, otp }) => {
        capturedRecipient = to;
        capturedOtp = otp;
      });

      const forgotRes = await request(app).post('/api/v1/auth/forgot-password').send({
        email: 'rohan@vermaoptics.in',
      });
      expect(forgotRes.status).toBe(200);
      expect(capturedRecipient).toBe('rohan@vermaoptics.in');
      expect(capturedOtp).toMatch(/^\d{6}$/);

      // Wrong OTP fails
      const badOtpRes = await request(app).post('/api/v1/auth/verify-reset-otp').send({
        email: 'rohan@vermaoptics.in',
        otp: capturedOtp === '000000' ? '111111' : '000000',
      });
      expect(badOtpRes.status).toBe(400);
      expect(badOtpRes.body.error.code).toBe('INVALID_RESET_OTP');

      // Valid OTP succeeds
      const verifyRes = await request(app).post('/api/v1/auth/verify-reset-otp').send({
        email: 'rohan@vermaoptics.in',
        otp: capturedOtp,
      });
      expect(verifyRes.status).toBe(200);
      expect(verifyRes.body.data.valid).toBe(true);

      // Reset password
      const resetRes = await request(app).post('/api/v1/auth/reset-password').send({
        email: 'rohan@vermaoptics.in',
        otp: capturedOtp,
        newPassword: 'NewPassword@456',
      });
      expect(resetRes.status).toBe(200);

      // Old refresh token should be revoked
      const activeSessions = await Session.find({ revokedAt: null });
      expect(activeSessions).toHaveLength(0);

      const refreshAfterReset = await request(app).post('/api/v1/auth/refresh').send({
        refreshToken: oldRefreshToken,
      });
      expect(refreshAfterReset.status).toBe(401);

      // Old password fails, new password succeeds
      const oldLogin = await request(app).post('/api/v1/auth/login').send({
        email: 'rohan@vermaoptics.in',
        password: 'OldPassword@123',
      });
      expect(oldLogin.status).toBe(401);

      const newLogin = await request(app).post('/api/v1/auth/login').send({
        email: 'rohan@vermaoptics.in',
        password: 'NewPassword@456',
      });
      expect(newLogin.status).toBe(200);
    });

    it('returns generic 200 for unknown emails without sending email', async () => {
      let sent = false;
      setMockMailSender(async () => {
        sent = true;
      });

      const res = await request(app).post('/api/v1/auth/forgot-password').send({
        email: 'nonexistent@example.com',
      });

      expect(res.status).toBe(200);
      expect(sent).toBe(false);
    });
  });
});
